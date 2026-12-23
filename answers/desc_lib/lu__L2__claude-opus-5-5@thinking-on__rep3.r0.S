    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .text
    .globl lu
    .type lu, @function
# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    xorl    %eax, %eax              # info = 0
    leaq    (,%rdi,8), %r9          # row stride in bytes
    xorq    %r8, %r8                # k = 0
    vmovupd .Labsmask(%rip), %xmm7

.Lkloop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # r11 = &A[k*n]
    movq    %r8, %r11
    imulq   %r9, %r11
    addq    %rsi, %r11

    # pivot search in column k, rows k..n-1
    leaq    (%r11,%r8,8), %rcx      # &A[k*n+k]
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     # max = |A[k][k]|
    movq    %r8, %rbx               # p = k
    leaq    1(%r8), %r12            # i = k+1
    movq    %rcx, %r13
.Lsearch:
    cmpq    %rdi, %r12
    jge     .Lsearch_end
    addq    %r9, %r13
    vmovsd  (%r13), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe     .Lsearch_next           # not strictly greater (or unordered)
    vmovapd %xmm1, %xmm0
    movq    %r12, %rbx
.Lsearch_next:
    incq    %r12
    jmp     .Lsearch
.Lsearch_end:
    movq    %rbx, (%rdx,%r8,8)      # ipiv[k] = p

    # zero pivot check
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnonzero
    jne     .Lnonzero
    testq   %rax, %rax
    jne     .Lnext
    leaq    1(%r8), %rax
    jmp     .Lnext

.Lnonzero:
    cmpq    %r8, %rbx
    je      .Lnoswap
    # swap rows k and p over all n columns
    movq    %rbx, %r12
    imulq   %r9, %r12
    addq    %rsi, %r12              # &A[p*n]
    xorq    %rcx, %rcx
.Lswap:
    movq    (%r11,%rcx,8), %r13
    movq    (%r12,%rcx,8), %r14
    movq    %r14, (%r11,%rcx,8)
    movq    %r13, (%r12,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lswap
.Lnoswap:
    vmovsd  (%r11,%r8,8), %xmm3     # pivot
    movq    %rdi, %r14
    subq    $4, %r14                # n-4

    leaq    1(%r8), %rcx            # i = k+1
    movq    %r11, %r12              # row pointer
.Lirow:
    cmpq    %rdi, %rcx
    jge     .Lnext
    addq    %r9, %r12               # &A[i*n]
    vmovsd  (%r12,%r8,8), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4     # l = A[i][k] / pivot
    vmovsd  %xmm4, (%r12,%r8,8)
    vbroadcastsd %xmm4, %ymm5

    leaq    1(%r8), %r13            # j = k+1
.Ljvec:
    cmpq    %r14, %r13
    jg      .Ljtail
    vmovupd (%r11,%r13,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd (%r12,%r13,8), %ymm1
    vsubpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%r13,8)
    addq    $4, %r13
    jmp     .Ljvec
.Ljtail:
    cmpq    %rdi, %r13
    jge     .Ljdone
    vmovsd  (%r11,%r13,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  (%r12,%r13,8), %xmm1
    vsubsd  %xmm6, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r13,8)
    incq    %r13
    jmp     .Ljtail
.Ljdone:
    incq    %rcx
    jmp     .Lirow

.Lnext:
    incq    %r8
    jmp     .Lkloop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
