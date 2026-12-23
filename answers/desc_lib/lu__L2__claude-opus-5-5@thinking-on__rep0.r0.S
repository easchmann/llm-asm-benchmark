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
    pushq   %r15

    xorl    %eax, %eax              # info = 0
    movq    %rdi, %r9
    shlq    $3, %r9                 # row stride in bytes
    vmovsd  .Labsmask(%rip), %xmm15 # abs mask (low lane)
    xorq    %r8, %r8                # k = 0
    movq    %rsi, %rbx              # rbx = &A[k][0]

.Lkloop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    (%rbx,%r8,8), %r10      # r10 = &A[k][k]

    # ---- pivot search ----
    movq    %r8, %r12               # best index
    vmovsd  (%r10), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # best |value|
    leaq    1(%r8), %r13            # i = k+1
    leaq    (%r10,%r9), %r14        # &A[k+1][k]
.Lsearch:
    cmpq    %rdi, %r13
    jge     .Lsearch_end
    vmovsd  (%r14), %xmm2
    vandpd  %xmm15, %xmm2, %xmm2
    vucomisd %xmm1, %xmm2
    jbe     .Lsearch_skip           # not strictly greater (or unordered)
    movq    %r13, %r12
    vmovapd %xmm2, %xmm1
.Lsearch_skip:
    incq    %r13
    addq    %r9, %r14
    jmp     .Lsearch
.Lsearch_end:
    movq    %r12, (%rdx,%r8,8)      # ipiv[k] = p

    # ---- zero pivot check ----
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm1
    jp      .Lnonzero
    jne     .Lnonzero
    testq   %rax, %rax
    jne     .Lnext
    leaq    1(%r8), %rax            # info = k+1
    jmp     .Lnext

.Lnonzero:
    # ---- row swap if needed ----
    cmpq    %r8, %r12
    je      .Lnoswap
    movq    %r12, %r15
    imulq   %r9, %r15
    addq    %rsi, %r15              # r15 = &A[p][0]
    xorq    %r14, %r14              # j = 0
.Lswap4:
    leaq    4(%r14), %r11
    cmpq    %rdi, %r11
    jg      .Lswap1
    vmovupd (%rbx,%r14,8), %ymm3
    vmovupd (%r15,%r14,8), %ymm4
    vmovupd %ymm4, (%rbx,%r14,8)
    vmovupd %ymm3, (%r15,%r14,8)
    movq    %r11, %r14
    jmp     .Lswap4
.Lswap1:
    cmpq    %rdi, %r14
    jge     .Lnoswap
    vmovsd  (%rbx,%r14,8), %xmm3
    vmovsd  (%r15,%r14,8), %xmm4
    vmovsd  %xmm4, (%rbx,%r14,8)
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Lswap1
.Lnoswap:

    # ---- scale column and update trailing submatrix ----
    vmovsd  (%r10), %xmm0           # pivot
    leaq    1(%r8), %r13            # i = k+1
    leaq    (%rbx,%r9), %rcx        # &A[i][0]
.Lrow:
    cmpq    %rdi, %r13
    jge     .Lnext
    vmovsd  (%rcx,%r8,8), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2     # l = A[i][k] / pivot
    vmovsd  %xmm2, (%rcx,%r8,8)
    vbroadcastsd %xmm2, %ymm2
    leaq    1(%r8), %r14            # j = k+1
.Lcol4:
    leaq    4(%r14), %r11
    cmpq    %rdi, %r11
    jg      .Lcol1
    vmovupd (%rbx,%r14,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%r14,8), %ymm4
    vsubpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r14,8)
    movq    %r11, %r14
    jmp     .Lcol4
.Lcol1:
    cmpq    %rdi, %r14
    jge     .Lrow_end
    vmovsd  (%rbx,%r14,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%r14,8), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r14,8)
    incq    %r14
    jmp     .Lcol1
.Lrow_end:
    addq    %r9, %rcx
    incq    %r13
    jmp     .Lrow

.Lnext:
    incq    %r8
    addq    %r9, %rbx
    jmp     .Lkloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
