-- {"id":984321,"ver":"1.0.3","libVer":"1.0.0","author":"Custom","dep":[]}

local baseURL = "https://novelphoenix.com"

local function shrinkURL(url)
    return url:gsub("^.-novelphoenix%.com", "")
end

local function expandURL(url)
    if url:sub(1, 4) == "http" then return url end
    return baseURL .. url
end

local function parseListings(doc)
    local novels = {}
    local seen = {}
    local nodes = doc:select("article, .novel-item, .list-novel .row, a[href*='/novel/']")

    for i = 0, nodes:size() - 1 do
        local el = nodes:get(i)
        local link = el:tagName() == "a" and el or el:selectFirst("h3 a, h2 a, .title a, a[href*='/novel/']")
        if link then
            local href = link:attr("href")
            if href and href ~= "" and not seen[href] then
                local title = link:attr("title")
                if not title or title == "" then
                    local titleEl = el:selectFirst("h3, h2, h4, .title, .novel-title")
                    title = titleEl and titleEl:text() or link:text()
                end
                if title and title ~= "" then
                    local img = el:selectFirst("img")
                    local dataSrc = img and img:attr("data-src") or ""
                    local src = img and img:attr("src") or ""
                    local cover = dataSrc ~= "" and dataSrc or src

                    seen[href] = true
                    table.insert(novels, Novel {
                        title = title,
                        link = shrinkURL(href),
                        imageURL = cover ~= "" and expandURL(cover) or ""
                    })
                end
            end
        end
    end

    return AsList(novels)
end

local function getListing(data)
    local page = data[PAGE] or 1
    local url = page == 1 and (baseURL .. "/") or (baseURL .. "/?page=" .. page)
    local doc = GETDocument(url)
    return parseListings(doc)
end

local function search(data)
    local query = data[QUERY] or ""
    local page = data[PAGE] or 1
    local url = baseURL .. "/?s=" .. query:gsub(" ", "+") .. "&page=" .. page
    local doc = GETDocument(url)
    return parseListings(doc)
end

local function parseNovel(novelURL, loadChapters)
    local doc = GETDocument(expandURL(novelURL))

    local title = doc:selectFirst("h1, .novel-title, .entry-title")
    local img = doc:selectFirst(".novel-cover img, .summary_image img, .wp-post-image, img")
    local desc = doc:selectFirst(".summary, .description, .synopsis, .entry-content p")

    local dataSrc = img and img:attr("data-src") or ""
    local src = img and img:attr("src") or ""
    local cover = dataSrc ~= "" and dataSrc or src

    local info = NovelInfo {
        title = title and title:text() or "Unknown Title",
        imageURL = cover ~= "" and expandURL(cover) or "",
        description = desc and desc:text() or ""
    }

    if loadChapters then
        local chapters = {}
        local seen = {}
        local order = 1
        local chNodes = doc:select("a[href*='/chapter'], .chapter-list a, .wp-manga-chapter a, #chapterlist a, .eplister a")

        for i = 0, chNodes:size() - 1 do
            local ch = chNodes:get(i)
            local href = ch:attr("href")
            if href and href ~= "" and not seen[href] then
                seen[href] = true
                table.insert(chapters, NovelChapter {
                    order = order,
                    title = ch:text(),
                    link = shrinkURL(href)
                })
                order = order + 1
            end
        end

        info:setChapters(AsList(chapters))
    end

    return info
end

local function getPassage(chapterURL)
    local doc = GETDocument(expandURL(chapterURL))
    local content = doc:selectFirst(".chapter-content, .reading-content, .entry-content, #chapter-content, article, main")
    if not content then return "Chapter content not found." end

    content:select("script, style, .ads, .advertisement, .sharedaddy, nav, header, footer"):remove()
    return pageOfElem(content, true)
end

return {
    id = 984321,
    name = "NovelPhoenix",
    baseURL = baseURL,
    imageURL = baseURL .. "/favicon.ico",
    hasSearch = true,
    isSearchIncrementing = true,
    chapterType = ChapterType.HTML,

    listings = {
        Listing("Recommended", true, getListing)
    },

    search = search,
    parseNovel = parseNovel,
    getPassage = getPassage,
    shrinkURL = shrinkURL,
    expandURL = expandURL
}
