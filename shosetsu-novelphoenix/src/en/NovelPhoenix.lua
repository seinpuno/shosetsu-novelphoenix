-- {"id":984321,"ver":"1.0.0","libVer":"1.0.0","author":"Custom","dep":[]}

local baseURL = "https://novelphoenix.com"

local function shrinkURL(url)
    return url:gsub("^.-novelphoenix%.com", "")
end

local function expandURL(url)
    if url:sub(1, 4) == "http" then return url end
    return baseURL .. url
end

local function parseListings(doc)
    -- Adjust ".item" / "article" if the site uses different card classes
    return map(doc:select("article, .novel-item, .list-novel .row"), function(el)
        local link = el:selectFirst("h3 a, h2 a, .title a, a")
        local img = el:selectFirst("img")
        if not link then return nil end

        return Novel {
            title = link:text(),
            link = shrinkURL(link:attr("href")),
            imageURL = img and expandURL(img:attr("data-src") ~= "" and img:attr("data-src") or img:attr("src")) or ""
        }
    end)
end

local function getListing(data)
    local page = data[PAGE] or 1
    local url = page == 1 and baseURL .. "/novels/" or (baseURL .. "/novels/page/" .. page .. "/")
    local doc = GETDocument(url)
    return parseListings(doc)
end

local function search(data)
    local query = data[QUERY] or ""
    local page = data[PAGE] or 1
    local url = baseURL .. "/page/" .. page .. "/?s=" .. query:gsub(" ", "+")
    local doc = GETDocument(url)
    return parseListings(doc)
end

local function parseNovel(novelURL, loadChapters)
    local doc = GETDocument(expandURL(novelURL))

    local title = doc:selectFirst("h1, .novel-title, .entry-title")
    local img = doc:selectFirst(".novel-cover img, .summary_image img, .wp-post-image")
    local desc = doc:selectFirst(".summary, .description, .entry-content p")

    local info = NovelInfo {
        title = title and title:text() or "Unknown Title",
        imageURL = img and expandURL(img:attr("data-src") ~= "" and img:attr("data-src") or img:attr("src")) or "",
        description = desc and desc:text() or ""
    }

    if loadChapters then
        local chapters = {}
        local order = 1
        -- Adjust selector to match chapter list links on the novel page
        local chNodes = doc:select(".chapter-list a, .wp-manga-chapter a, #chapterlist a, .eplister a")
        for i = chNodes:size() - 1, 0, -1 do
            local ch = chNodes:get(i)
            table.insert(chapters, NovelChapter {
                order = order,
                title = ch:text(),
                link = shrinkURL(ch:attr("href"))
            })
            order = order + 1
        end
        info:setChapters(AsList(chapters))
    end

    return info
end

local function getPassage(chapterURL)
    local doc = GETDocument(expandURL(chapterURL))
    -- Adjust selector to match the main chapter text container
    local content = doc:selectFirst(".chapter-content, .reading-content, .entry-content, #chapter-content")
    if not content then return "Chapter content not found." end

    -- Remove common clutter elements
    content:select("script, style, .ads, .advertisement, .sharedaddy"):remove()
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
        Listing("All Novels", true, getListing)
    },

    search = search,
    parseNovel = parseNovel,
    getPassage = getPassage,
    shrinkURL = shrinkURL,
    expandURL = expandURL
}
