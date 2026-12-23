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
    leaq    (,%rdi,8), %r9          # row stride in bytes
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r10              # rowk = A
    movabsq $0x7fffffffffffffff, %rcx
    vmovq   %rcx, %xmm7             # abs mask

.Lk_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    (%r10,%r8,8), %r11      # &A[k][k]
    vmovsd  (%r11), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     # max = |A[k][k]|
    movq    %r8, %rcx               # p = k
    leaq    1(%r8), %rbx            # i = k+1
    movq    %r11, %r12
.Lpiv_loop:
    cmpq    %rdi, %rbx
    jge     .Lpiv_done
    addq    %r9, %r12               # &A[i][k]
    vmovsd  (%r12), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe     .Lpiv_next              # not (xmm1 > xmm0)
    vmovapd %xmm1, %xmm0
    movq    %rbx, %rcx
.Lpiv_next:
    incq    %rbx
    jmp     .Lpiv_loop
.Lpiv_done:
    movq    %rcx, (%rdx,%r8,8)      # ipiv[k] = p

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnonzero
    jne     .Lnonzero
    # zero pivot column
    testq   %rax, %rax
    jnz     .Lnext
    leaq    1(%r8), %rax
    jmp     .Lnext

.Lnonzero:
    cmpq    %r8, %rcx
    je      .Lnoswap
    # swap rows k and p over full length
    movq    %rcx, %r12
    imulq   %r9, %r12
    addq    %rsi, %r12              # rowp
    movq    %r10, %r13              # rowk
    movq    %rdi, %r14              # count
.Lswap4:
    cmpq    $4, %r14
    jl      .Lswap_tail
    vmovupd (%r13), %ymm1
    vmovupd (%r12), %ymm2
    vmovupd %ymm2, (%r13)
    vmovupd %ymm1, (%r12)
    addq    $32, %r13
    addq    $32, %r12
    subq    $4, %r14
    jmp     .Lswap4
.Lswap_tail:
    testq   %r14, %r14
    jz      .Lnoswap
    vmovsd  (%r13), %xmm1
    vmovsd  (%r12), %xmm2
    vmovsd  %xmm2, (%r13)
    vmovsd  %xmm1, (%r12)
    addq    $8, %r13
    addq    $8, %r12
    decq    %r14
    jmp     .Lswap_tail

.Lnoswap:
    vmovsd  (%r11), %xmm3           # d = A[k][k]
    movq    %rdi, %r15
    subq    %r8, %r15
    decq    %r15                    # m = n-k-1
    movq    %r15, %rbx              # rows remaining
    leaq    (%r11,%r9), %r12        # &A[k+1][k]
.Lrow_loop:
    testq   %rbx, %rbx
    jz      .Lnext
    vmovsd  (%r12), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4     # l = A[i][k] / d
    vmovsd  %xmm4, (%r12)
    vbroadcastsd %xmm4, %ymm4
    leaq    8(%r11), %r13           # &A[k][k+1]
    leaq    8(%r12), %r14           # &A[i][k+1]
    movq    %r15, %rcx
.Lupd4:
    cmpq    $4, %rcx
    jl      .Lupd_tail
    vmovupd (%r13), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r14), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14)
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %rcx
    jmp     .Lupd4
.Lupd_tail:
    testq   %rcx, %rcx
    jz      .Lrow_next
    vmovsd  (%r13), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r14), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rcx
    jmp     .Lupd_tail
.Lrow_next:
    addq    %r9, %r12
    decq    %rbx
    jmp     .Lrow_loop

.Lnext:
    incq    %r8
    addq    %r9, %r10
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
