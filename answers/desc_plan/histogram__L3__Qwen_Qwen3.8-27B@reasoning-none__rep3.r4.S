    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # System V AMD64 ABI

    # r10 = data pointer
    # rcx = hist base pointer
    # rdi = counter (n)

    movq %rsi, %r10        # r10 = data pointer

    testq %rdi, %rdi
    jz .Ldone

.Lloop:
    movq (%r10), %rax      # load data[i]
    addq $8, %r10          # advance data pointer
    addq $1, (%rcx, %rax, 8) # hist[data[i]]++
    decq %rdi
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
