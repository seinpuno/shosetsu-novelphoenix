-- {"id":984321,"ver":"1.1.6","libVer":"1.0.0","author":"Custom","dep":[]}

local baseURL = "https://novelphoenix.com"

local function trim(s)
    if not s then return "" end
    return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function urlEncode(str)
    if not str then return "" end
    str = tostring(str):gsub("\n", "\r\n")
    str = str:gsub("([^%w %-%_%.%~])", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
    return str:gsub(" ", "+")
end

local function toList(tbl)
    if type(AsList) == "function" then
        return AsList(tbl)
    end
    return tbl
end

local function makeNovel(fields)
    if type(Novel) == "function" then
        return Novel(fields)
    end
    return fields
end

local function makeListing(name, isIncrementing, fn)
    if type(Listing) == "function" then
        return Listing(name, isIncrementing, fn)
    end
    return { name = name, isIncrementing = isIncrementing, fn = fn }
end

local function shrinkURL(url)
    if not url then return "" end
    return tostring(url):gsub("^https?://[^/]+", "")
end

local function expandURL(url)
    if not url or url == "" then return "" end
    url = tostring(url)
    if url:sub(1, 4) == "http" then return url end
    if url:sub(1, 2) == "//" then return "https:" .. url end
    if url:sub(1, 1) ~= "/" then url = "/" .. url end
    return baseURL .. url
end

local function isValidCover(url)
    if not url or url == "" then return false end
    local lower = tostring(url):lower()
    if lower:find("data:image") == 1 then return false end
    if lower:find("favicon") or lower:find("logo") or lower:find("placeholder") then return false end
    return true
end

local function pickCover(container)
    if not container then return "" end
    local imgs = container:select("img")
    for i = 0, imgs:size() - 1 do
        local img = imgs:get(i)
        local srcset = img:attr("srcset")
        local candidates = {
            img:attr("data-src"),
            img:attr("data-lazy-src"),
            (srcset and srcset ~= "") and srcset:match("([^,%s]+)") or "",
            img:attr("src")
        }
        for _, c in ipairs(candidates) do
            local url = expandURL(trim(c))
            if isValidCover(url) then
                return url
            end
        end
    end
    return ""
end

local function parseListings(doc)
    local novels = {}
    local seen = {}
    if not doc then return toList(novels) end

    local nodes = doc:select("article a[href*='/novel/'], .novel-item a[href*='/novel/'], .novel-list a[href*='/novel/'], a[href*='/novel/']")

    for i = 0, nodes:size() - 1 do
        local a = nodes:get(i)
        local href = trim(a:attr("href"))
        if href ~= "" and not href:find("/chapter") and not href:find("#") then
            local key = shrinkURL(href):gsub("/+$", "")
            if key ~= "/novel" and not seen[key] then
                local titleEl = a:selectFirst("h1, h2, h3, h4, .title, .novel-title")
                local title = trim(titleEl and titleEl:text() or (a:attr("title") ~= "" and a:attr("title") or a:text()))
                title = title:gsub("^%d+%s+", "")

                if title ~= "" and #title > 1 and not title:lower():find("^chapter%s+%d+") then
                    seen[key] = true
                    local parent = a:parent()
                    local cover = pickCover(a)
                    if cover == "" and parent then
                        cover = pickCover(parent)
                    end

                    table.insert(novels, makeNovel({
                        title = title,
                        link = key,
                        imageURL = cover
                    }))
                end
            end
        end
    end

    return toList(novels)
end

local function pagedURL(basePath, page, extraQuery)
    local sep = basePath:find("?", 1, true) and "&" or "?"
    local url = baseURL .. basePath
    if extraQuery and extraQuery ~= "" then
        url = url .. sep .. extraQuery
        sep = "&"
    end
    if page > 1 then
        url = url .. sep .. "page=" .. page
    end
    return url
end

local function getRecommended(data)
    local page = (data and data[PAGE or "page"]) or 1
    local url = page == 1 and (baseURL .. "/") or pagedURL("/", page, nil)
    return parseListings(GETDocument(url))
end

local function getBrowse(data)
    local page = (data and data[PAGE or "page"]) or 1
    return parseListings(GETDocument(pagedURL("/genre-all/sort-new/status-all/all-novel", page, nil)))
end

local function getRankings(data)
    local page = (data and data[PAGE or "page"]) or 1
    return parseListings(GETDocument(pagedURL("/ranking", page, nil)))
end

local function getUpdates(data)
    local page = (data and data[PAGE or "page"]) or 1
    return parseListings(GETDocument(pagedURL("/latest-release-novels", page, nil)))
end

-- Filter IDs (0-indexed for Shosetsu)
local FILTER_SEARCH_TYPE = 0
local FILTER_SORT = 1
local FILTER_STATUS = 2
local FILTER_RATING = 3
local FILTER_CH_MIN = 4
local FILTER_CH_MAX = 5
local FILTER_GENRES = 6
local FILTER_TAGS = 7

local SEARCH_TYPES = { "Title", "Author" }
local SEARCH_TYPE_VALS = { "title", "author" }

local SORT_NAMES = { "Trending" }
local SORT_VALS = { "trending" }

local STATUS_NAMES = { "All" }
local STATUS_VALS = { "0" }

local function appendCSVIds(params, key, csv)
    if not csv or csv == "" then return end
    for id in tostring(csv):gmatch("(%d+)") do
        table.insert(params, key .. "=" .. id)
    end
end

local function search(data)
    local qKey = QUERY or "query"
    local pKey = PAGE or "page"
    local query = trim((data and data[qKey]) or "")
    local page = (data and data[pKey]) or 1

    -- If user typed a keyword, use /search with Title or Author
    if query ~= "" then
        local stIdx = (data and data[FILTER_SEARCH_TYPE]) or 0
        local stVal = SEARCH_TYPE_VALS[stIdx + 1] or "title"
        local url = baseURL .. "/search?keyword=" .. urlEncode(query) .. "&type=" .. stVal
        if page > 1 then
            url = url .. "&page=" .. page
        end
        return parseListings(GETDocument(url))
    end

    -- Otherwise use /search-adv with filters
    local sortIdx = (data and data[FILTER_SORT]) or 0
    local statusIdx = (data and data[FILTER_STATUS]) or 0
    local rating = trim((data and data[FILTER_RATING]) or "0")
    local chMin = trim((data and data[FILTER_CH_MIN]) or "0")
    local chMax = trim((data and data[FILTER_CH_MAX]) or "15000")
    local genresCSV = trim((data and data[FILTER_GENRES]) or "")
    local tagsCSV = trim((data and data[FILTER_TAGS]) or "")

    local params = {
        "ctgcon=and",
        "country_id=-1",
        "content_rating=-1",
        "latest_release_date=-1",
        "ratcon=min",
        "rating=" .. (rating ~= "" and rating or "0"),
        "status=" .. (STATUS_VALS[statusIdx + 1] or "0"),
        "sort=" .. (SORT_VALS[sortIdx + 1] or "trending"),
        "chapter_min=" .. (chMin ~= "" and chMin or "0"),
        "chapter_max=" .. (chMax ~= "" and chMax or "15000"),
        "tagcon=and"
    }

    appendCSVIds(params, "categories%5B%5D", genresCSV)
    appendCSVIds(params, "tags%5B%5D", tagsCSV)

    if page > 1 then
        table.insert(params, "page=" .. page)
    end

    local url = baseURL .. "/search-adv?" .. table.concat(params, "&")
    return parseListings(GETDocument(url))
end

local function parseNovel(novelURL, loadChapters)
    local fullURL = expandURL(novelURL):gsub("/+$", "")
    local doc = GETDocument(fullURL)

    local h1 = doc:selectFirst("h1, .novel-title, .entry-title")
    local title = trim(h1 and h1:text() or "Unknown Title")

    local cover = pickCover(doc:selectFirst(".novel-cover, .cover, .summary_image, main"))
    if cover == "" then
        cover = pickCover(doc)
    end

    local descEl = doc:selectFirst(".summary, .description, .synopsis, [class*='synopsis'], [class*='summary']")
    local desc = trim(descEl and descEl:text() or "")
    desc = desc:gsub("^Summary%s+", "")

    local info = NovelInfo {
        title = title,
        imageURL = cover,
        description = desc
    }

    if loadChapters then
        local chapters = {}
        local seen = {}
        local page = 1
        local maxPages = 100

        while page <= maxPages do
            local chURL = fullURL .. "/chapters"
            if page > 1 then
                chURL = chURL .. "?page=" .. page
            end

            local chDoc = GETDocument(chURL)
            local chNodes = chDoc:select("ul.chapter-list li a")
            local addedOnPage = 0

            for i = 0, chNodes:size() - 1 do
                local a = chNodes:get(i)
                local href = trim(a:attr("href"))
                local key = shrinkURL(href)

                if key ~= "" and not seen[key] then
                    seen[key] = true
                    local noEl = a:selectFirst("span.chapter-no")
                    local titleEl = a:selectFirst("strong.chapter-title")
                    local noText = trim(noEl and noEl:text() or "")
                    local titleText = trim(titleEl and titleEl:text() or "")

                    local chTitle = ""
                    if noText ~= "" and titleText ~= "" then
                        chTitle = noText .. " " .. titleText
                    elseif noText ~= "" then
                        chTitle = noText
                    elseif titleText ~= "" then
                        chTitle = titleText
                    else
                        chTitle = trim(a:text())
                    end

                    table.insert(chapters, NovelChapter {
                        order = #chapters + 1,
                        title = chTitle ~= "" and chTitle or ("Chapter " .. (#chapters + 1)),
                        link = key
                    })
                    addedOnPage = addedOnPage + 1
                end
            end

            if addedOnPage == 0 then
                break
            end

            local nextLink = chDoc:selectFirst("a[rel='next'], a[href*='page=" .. (page + 1) .. "']")
            if not nextLink then
                break
            end

            page = page + 1
        end

        info:setChapters(toList(chapters))
    end

    return info
end

local function getPassage(chapterURL)
    local doc = GETDocument(expandURL(chapterURL))
    local content = doc:selectFirst("#chapter-container, .chapter-content, #chapter-content, .reading-content")
    if not content then
        content = doc:selectFirst("article .content, main article, main, article")
    end
    if not content then
        return "Chapter content not found."
    end

    content:select("script, style, noscript, nav, header, footer, iframe, svg, button, select, form, input, .ads, .advertisement, .comments, .chapter-nav, .reader-controls, [class*='scroll'], [id*='scroll']"):remove()

    local blocks = content:select("a, div, span, p")
    for i = 0, blocks:size() - 1 do
        local el = blocks:get(i)
        local t = trim(el:text()):lower()
        if t == "[ ... words ]" or t == "restore scroll position" or t == "settings" then
            el:remove()
        end
    end

    return pageOfElem(content, true)
end

local searchFilters = {
    DropdownFilter(FILTER_SEARCH_TYPE, "Search By", SEARCH_TYPES),
    DropdownFilter(FILTER_SORT, "Sort Results", SORT_NAMES),
    DropdownFilter(FILTER_STATUS, "Status", STATUS_NAMES),
    TextFilter(FILTER_RATING, "Min Rating (e.g. 0, 3, 4)"),
    TextFilter(FILTER_CH_MIN, "Min Chapters (default 0)"),
    TextFilter(FILTER_CH_MAX, "Max Chapters (default 15000)"),
    TextFilter(FILTER_GENRES, "Genre IDs (comma-separated, e.g. 3,6)"),
    TextFilter(FILTER_TAGS, "Tag IDs (comma-separated, e.g. 157)")
}

local ext = {
    id = 984321,
    name = "NovelPhoenix",
    baseURL = baseURL,
    imageURL = baseURL .. "/favicon.ico",
    hasSearch = true,
    isSearchIncrementing = true,
    chapterType = ChapterType.HTML,

    listings = {
        makeListing("Recommended", true, getRecommended),
        makeListing("Browse", true, getBrowse),
        makeListing("Rankings", true, getRankings),
        makeListing("Updates", true, getUpdates)
    },

    searchFilters = searchFilters,
    search = search,
    parseNovel = parseNovel,
    getPassage = getPassage,
    shrinkURL = shrinkURL,
    expandURL = expandURL
}

return ext
