.globl scal
.type scal, @function
scal:
    # rdi = n (long), xmm0 = a (double), rdx = x (double*)

    # Broadcast a into xmm1 using SSE2 (unpcklpd)
    movq %xmm0, %rax
    movq %rax, %xmm1
    unpcklpd %xmm0, %xmm1

    # rcx = n / 2 (number of 2-element vectors)
    movq %rdi, %rcx
    shrq $1, %rcx

    # r8 = n & 1 (remainder)
    movq %rdi, %r8
    andq $1, %r8

    testq %rcx, %rcx
    jz .Lscalar

.Lvector:
    movupd (%rdx), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rdx)
    addq $16, %rdx
    decq %rcx
    jnz .Lvector

.Lscalar:
    testq %r8, %r8
    jz .Ldone
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx)

.Ldone:
    ret
.size scal, .-scal
