.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq %rdi, %rcx          # remaining element count
    movq %rsi, %rdx          # current pointer

    # duplicate scalar a into both halves of xmm1
    movsd %xmm0, %xmm1       # xmm1[0] = a
    unpcklpd %xmm1, %xmm1    # xmm1 = [a, a]

    # process 2 doubles at a time using SSE2
.Lloop2:
    cmpq $2, %rcx
    jl .Lloop1
    movupd (%rdx), %xmm2
    mulpd %xmm1, %xmm2
    movupd %xmm2, (%rdx)
    addq $16, %rdx
    subq $2, %rcx
    jmp .Lloop2

    # handle the final remaining element (if any)
.Lloop1:
    testq %rcx, %rcx
    jz .Ldone
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rdx
    decq %rcx
    jmp .Lloop1

.Ldone:
    ret
