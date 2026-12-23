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
    movddup   %xmm0, %xmm1

    # Check if we can enter the vector loop (n >= 2)
    cmp     $2, %rdi
    jl      .Lscalar

.Lvector:
    # Load x[i], x[i+1]
    movupd    (%rdx), %xmm2
    # Load y[i], y[i+1]
    movupd    (%rcx), %xmm3
    # Multiply x by a
    mulpd     %xmm1, %xmm2
    # Add to y
    addpd     %xmm2, %xmm3
    # Store result
    movupd    %xmm3, (%rcx)

    # Advance pointers
    add     $16, %rdx
    add     $16, %rcx
    # Decrement counter by 2
    sub     $2, %rdi

    # Check if more vector work
    cmp     $2, %rdi
    jae     .Lvector

.Lscalar:
    # Check if there is one remaining element
    test    %rdi, %rdi
    je      .Lend

    # Load x[i]
    movsd   (%rdx), %xmm2
    # Multiply by a (scalar)
    mulsd   %xmm0, %xmm2
    # Load y[i]
    movsd   (%rcx), %xmm3
    # Add
    addsd   %xmm2, %xmm3
    # Store
    movsd   %xmm3, (%rcx)

.Lend:
    ret
    .size axpy, .-axpy
