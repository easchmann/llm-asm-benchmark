    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # System V AMD64 ABI: caller-saved registers available for use:
    # rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    #
    # Strategy:
    # r10 = data pointer (advance through data)
    # rcx = hist base pointer (keep as is)
    # rdi = counter (n)
    # rax = temp for loaded value
    #
    # Loop body:
    #   rax = data[i]
    #   data[i+1] = data + 8
    #   hist[data[i]]++
    #   n--
    #   if n != 0, loop

    mov r10, rsi          # r10 = data pointer
    # rcx already has hist pointer
    # rdi already has n

    test rdi, rdi
    jz .Ldone

.Lloop:
    mov rax, [r10]        # load data[i]
    add r10, 8            # advance data pointer
    incq [rcx + rax*8]    # hist[data[i]]++
    dec rdi
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
