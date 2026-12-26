    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 ABI):
    #   rdi = n
    #   xmm0 = a
    #   rdx = x
    #   rcx = y

    # Broadcast a to both lanes of xmm1
    movddup   xmm1, xmm0

    # Check if we can enter the vector loop (n >= 2)
    cmp     rdi, $2
    jl      .Lscalar

.Lvector:
    # Load x[i], x[i+1]
    movupd    xmm2, (rdx)
    # Load y[i], y[i+1]
    movupd    xmm3, (rcx)
    # Multiply x by a
    mulpd     xmm2, xmm1
    # Add to y
    addpd     xmm3, xmm2
    # Store result
    movupd    (rcx), xmm3

    # Advance pointers
    add     rdx, $16
    add     rcx, $16
    # Decrement counter by 2
    sub     rdi, $2

    # Check if more vector work
    cmp     rdi, $2
    jae     .Lvector

.Lscalar:
    # Check if there is one remaining element
    test    rdi, rdi
    je      .Lend

    # Load x[i]
    movsd   xmm2, (rdx)
    # Multiply by a (scalar)
    mulsd   xmm2, xmm0
    # Load y[i]
    movsd   xmm3, (rcx)
    # Add
    addsd   xmm3, xmm2
    # Store
    movsd   (rcx), xmm3

.Lend:
    ret
    .size axpy, .-axpy
