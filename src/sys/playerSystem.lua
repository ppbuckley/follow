Object = require("src.utils.classic")

PlayerSystem = Object:extend()

function PlayerSystem:new(sysGrid)
    local cells = {0}
    local points = sysGrid:lineToVertices(cells)
    local bounds = sysGrid:cellsToBounds(points)
    local size = db.components.size[sysGrid.id]
    local solutionSpace = {
        size - (bounds.x2 - bounds.x1),
        size - (bounds.y2 - bounds.y1)
    }

    local x, y = unpack(solutionSpace)
    local size = db.components.size[sysGrid.id]
    local solutionMatrix = {}
    for i = 0, x - 1 do
        for j = 0, y - 1 do
            local shifted = table.copy(cells)
            shifted = table.add(shifted, i - bounds.x1)
            shifted = table.add(shifted, (j - bounds.y1) * size)
            if not solutionMatrix[i] then
                solutionMatrix[i] = {}
            end
            solutionMatrix[i][j] = self:isLineValid(shifted, sysGrid)
        end
    end

    self.line = db:createEntity({
        cells = cells,
        points = points,
        bounds = bounds,
        solutionSpace = solutionSpace,
        solutionMatrix = solutionMatrix
    })

    self.path = db:createEntity({})

    self.clues = db:createEntity({
        cardinals = self:cellsToCardinals(cells, size)
    })
end

function PlayerSystem:loadLineData(path)
    db.components.cells[self.path] = path
    -- self:updateLine(path)
    local sysGrid = orchestrator.sysGrid
    local size = db.components.size[sysGrid.id]
    db.components.cardinals[self.clues] = self:cellsToCardinals(path, size)
end

function PlayerSystem:moveActivePoint(key, sysGrid)
    local size = db.components.size[sysGrid.id]
    local dirs = {}
    dirs["right"] = { 1, "add"}
    dirs["left"] = { -1, "add"}
    dirs["down"] = { size, "add"}
    dirs["up"] = { -size, "add"}
    dirs["backspace"] = { true, "add"}
    dirs["delete"] = { true, "add"}
    dirs["d"] = { 1, "shift"}
    dirs["a"] = { -1, "shift"}
    dirs["s"] = { size, "shift"}
    dirs["w"] = { -size, "shift"}

    local dir = dirs[key]

    if not dir then return end

    local direction, moveType = unpack(dir)


    if moveType == "add" then
        local cells = db.components.cells[self.line]
        if key == "backspace" or key == "delete" then
            if #cells > 1 then
                table.remove(cells, #cells)
            end
        else
            local lastCell = cells[#cells]
            local newDir = lastCell + direction
            local noCardinal = checkCardinal(lastCell, direction, size)
            local noCells = lume.any(cells, function (cell)
                return cell == newDir
            end)

            -- Moving point shouldn't go beyond game bounds. Assumes square bounds
            if noCardinal or noCells then return end

            table.insert(cells, newDir)
        end
    elseif moveType == "shift" then
        self:shiftCells(self.line, direction, size)
    end

    self:updateLine()
end

function PlayerSystem:shiftCells(id, dir, size)
    local bounds = db.components.bounds[id]
    local topLeft = orchestrator.sysGrid:getCell({ bounds.x1, bounds.y1 }, size)
    local bottomRight = orchestrator.sysGrid:getCell({ bounds.x2, bounds.y2 }, size)
    
    local noCardinal1 = checkCardinal(topLeft, dir, size)
    local noCardinal2 = checkCardinal(bottomRight, dir, size)

    if noCardinal1 or noCardinal2 then return end

    db.components.cells[id] = table.add(db.components.cells[id], dir)
    self:updateLine()
end

function PlayerSystem:updateLine(path)
    local id = self.line
    local sysGrid = orchestrator.sysGrid
    local cells = path or db.components.cells[id]
    db.components.cells[self.line] = cells
    local points = sysGrid:lineToVertices(cells)
    local bounds = sysGrid:cellsToBounds(points)
    local size = db.components.size[sysGrid.id]
    local solutionSpace = {
        size - (bounds.x2 - bounds.x1),
        size - (bounds.y2 - bounds.y1)
    }

    local x, y = unpack(solutionSpace)
    local size = db.components.size[sysGrid.id]
    local solutionMatrix = {}
    for i = 0, x - 1 do
        for j = 0, y - 1 do
            local shifted = table.copy(cells)
            shifted = table.add(shifted, i - bounds.x1)
            shifted = table.add(shifted, (j - bounds.y1) * size)
            if not solutionMatrix[i] then
                solutionMatrix[i] = {}
            end
            solutionMatrix[i][j] = self:isLineValid(shifted, sysGrid)
        end
    end

    db:addComponent(id, 'points', points)
    db:addComponent(id, 'bounds', bounds)
    db:addComponent(id, 'solutionSpace', solutionSpace)
    db:addComponent(id, 'solutionMatrix', solutionMatrix)

    -- db.components.cardinals[self.clues] = self:cellsToCardinals(cells, size)
end

function PlayerSystem:cellsToCardinals(cells, size)
    local cardinalMap = {
        [1] = "E",
        [-1] = "W",
        [size] = "S",
        [-size] = "N"
    }

    return lume.map(table.arange(1,#cells), function (i)
        local dir = cells[i+1] - cells[i]
        return cardinalMap[dir]
    end)
end

function PlayerSystem:isLineValid(cells, sysGrid)
    local gridCells = db.components.cells[sysGrid.id]
    local validLine = lume.all(cells, function (cell)
        local statusHandler = db.components.statusHandler[gridCells[cell]]
        return statusHandler.callback()
    end)

    return validLine
end

function PlayerSystem:guessSolution(cell)
    local guessedCell = db.components.cellNum[cell]
    local solution = db.components.cells[self.path][1]

    orchestrator:resolveGuess(guessedCell == solution)
end

function checkCardinal(cell, dir, size)
    local newDir = cell + dir
    local noRight = dir == 1 and cell % size == (size - 1)
    local noLeft = dir == -1 and cell % size == 0
    local noUp = newDir < 0
    local noDown = newDir > math.pow(size, 2) - 1

    return noRight or noLeft or noUp or noDown
end