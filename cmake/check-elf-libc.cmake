function(elf_libc_error out elf_file requested readelf)
    execute_process(
        COMMAND "${readelf}" -lW "${elf_file}"
        RESULT_VARIABLE status
        OUTPUT_VARIABLE headers
        ERROR_VARIABLE error
        ERROR_STRIP_TRAILING_WHITESPACE
    )
    if(NOT status STREQUAL "0")
        set(cause "cannot read the ELF interpreter for LIBC=${requested}: ${error}")
    elseif(headers MATCHES "Requesting program interpreter: ([^]]+)")
        set(interpreter "${CMAKE_MATCH_1}")
        if((requested STREQUAL "glibc" AND interpreter MATCHES "/ld-linux[^/]*\\.so\\.")
           OR (requested STREQUAL "musl" AND interpreter MATCHES "/ld-musl-[^/]*\\.so\\."))
            set(cause "")
        else()
            set(cause "LIBC=${requested} does not match ELF interpreter ${interpreter}")
        endif()
    else()
        set(cause "LIBC=${requested} requires a dynamically linked executable")
    endif()
    set(${out} "${cause}" PARENT_SCOPE)
endfunction()

if(CMAKE_SCRIPT_MODE_FILE STREQUAL CMAKE_CURRENT_LIST_FILE)
    elf_libc_error(cause "${LIBC_ELF}" "${REQUESTED_LIBC}" "${LIBC_READELF}")
    if(cause)
        file(REMOVE "${LIBC_ELF}")
        message(FATAL_ERROR "${LIBC_ELF}: ${cause}")
    endif()
endif()
