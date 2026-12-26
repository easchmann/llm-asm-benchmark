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
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r10              # r10 = &A[k][0]
    leaq    -4(%rdi), %r15          # n - 4 (signed)
    movabsq $0x7fffffffffffffff, %rcx
    vmovq   %rcx, %xmm7             # abs mask

.Lk_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # ---- pivot search ----
    leaq    (%r10,%r8,8), %r11      # &A[k][k]
    vmovsd  (%r11), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     # max = |A[k][k]|
    movq    %r8, %rcx               # p = k
    leaq    1(%r8), %rbx            # i = k+1
    movq    %r11, %r12
.Ls_loop:
    cmpq    %rdi, %rbx
    jge     .Ls_done
    addq    %r9, %r12
    vmovsd  (%r12), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1           # xmm1 > xmm0 ?
    jbe     .Ls_next
    vmovapd %xmm1, %xmm0
    movq    %rbx, %rcx
.Ls_next:
    incq    %rbx
    jmp     .Ls_loop
.Ls_done:
    movq    %rcx, (%rdx,%r8,8)      # ipiv[k] = p

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnonzero
    jne     .Lnonzero
    # zero pivot
    testq   %rax, %rax
    jnz     .Lk_next
    leaq    1(%r8), %rax
    jmp     .Lk_next

.Lnonzero:
    cmpq    %r8, %rcx
    je      .Lnoswap
    # ---- swap rows k and p ----
    movq    %rcx, %r13
    imulq   %r9, %r13
    addq    %rsi, %r13              # r13 = &A[p][0]
    xorl    %r14d, %r14d            # j = 0
.Lsw_vec:
    cmpq    %r15, %r14
    jg      .Lsw_tail
    vmovupd (%r10,%r14,8), %ymm1
    vmovupd (%r13,%r14,8), %ymm2
    vmovupd %ymm2, (%r10,%r14,8)
    vmovupd %ymm1, (%r13,%r14,8)
    addq    $4, %r14
    jmp     .Lsw_vec
.Lsw_tail:
    cmpq    %rdi, %r14
    jge     .Lnoswap
    vmovsd  (%r10,%r14,8), %xmm1
    vmovsd  (%r13,%r14,8), %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)
    vmovsd  %xmm1, (%r13,%r14,8)
    incq    %r14
    jmp     .Lsw_tail

.Lnoswap:
    vmovsd  (%r11), %xmm3           # pivot value
    leaq    1(%r8), %rbx            # i = k+1
    movq    %r10, %r12              # row pointer
.Li_loop:
    cmpq    %rdi, %rbx
    jge     .Lk_next
    addq    %r9, %r12               # r12 = &A[i][0]
    vmovsd  (%r12,%r8,8), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4     # l = A[i][k] / A[k][k]
    vmovsd  %xmm4, (%r12,%r8,8)
    vbroadcastsd %xmm4, %ymm5
    leaq    1(%r8), %r14            # j = k+1
.Lj_vec:
    cmpq    %r15, %r14
    jg      .Lj_tail
    vmovupd (%r10,%r14,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd (%r12,%r14,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r14,8)
    addq    $4, %r14
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %rdi, %r14
    jge     .Li_next
    vmovsd  (%r10,%r14,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%r12,%r14,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r14,8)
    incq    %r14
    jmp     .Lj_tail
.Li_next:
    incq    %rbx
    jmp     .Li_loop

.Lk_next:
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
