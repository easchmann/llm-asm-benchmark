    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # System V AMD64 ABI

    # r10 = data pointer
    # rcx = hist base pointer
    # rdi = counter (n)

    mov r10, rsi          # r10 = data pointer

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
