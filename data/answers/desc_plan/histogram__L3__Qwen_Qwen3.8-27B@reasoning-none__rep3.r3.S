    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # System V AMD64 ABI

    # r10 = data pointer
    # rcx = hist base pointer
    # rdi = counter (n)

    movq r10, rsi          # r10 = data pointer

    testq rdi, rdi
    jz .Ldone

.Lloop:
    movq rax, [r10]        # load data[i]
    addq r10, $8           # advance data pointer
    addq $1, [rcx + rax*8] # hist[data[i]]++
    decq rdi
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
