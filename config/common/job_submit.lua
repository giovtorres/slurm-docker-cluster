function slurm_job_submit(job_desc, part_list, submit_uid)
    local script = job_desc.script
    if not script then
        return slurm.SUCCESS
    end

    for line in script:gmatch("[^\r\n]+") do
        if line:match("^#NERSC_QSS%s+") then
            local amount, unit =
                line:match("^#NERSC_QSS%s+(%d+)%s+(%S+)%s*$")

            if not amount or unit ~= "BW" or tonumber(amount) < 1 then
                slurm.log_user("Expected: #NERSC_QSS <positive integer> BW")
                return slurm.ERROR
            end

            local requested = "qss:" .. amount
            local existing = job_desc.licenses

            -- Reject a second request for the same license rather than
            -- accidentally specifying it twice.
            if existing and existing ~= "" then
                for entry in existing:gmatch("[^,]+") do
                    if entry:match("^%s*([^:%s]+)") == "qss" then
                        slurm.log_user("qss was already requested with --licenses")
                        return slurm.ERROR
                    end
                end
                job_desc.licenses = existing .. "," .. requested
            else
                job_desc.licenses = requested
            end
            return slurm.SUCCESS
        end
    end
    return slurm.SUCCESS
end


function slurm_job_modify(job_desc, job_rec, part_list, modify_uid)
  return slurm.SUCCESS
end
