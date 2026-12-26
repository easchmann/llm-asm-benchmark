.text

/*
 * Compute Z = X * Y, where:
 *   X is rows x inner, Y is inner x cols, and Z is rows x cols.
 * All matrices are row-major.
 *
 * The macro is instantiated three times, so no function calls are made.
 */
.macro MATMUL rows, inner, cols, xmat, ymat, zmat
    movq    \rows,  %r8             /* rows remaining */
    movq    \inner, %r9             /* inner dimension */
    movq    \cols,  %r10            /* number of columns */
    movq    \xmat,  %rsi            /* current X row */
    movq    \ymat,  %rdx            /* Y base */
    movq    \zmat,  %rdi            /* current Z row */

.Lmm_row_\@:
    xorl    %ecx, %ecx              /* j = 0 */

/* Process 32 columns at a time using eight vector accumulators. */
.Lmm_full_check_\@:
    leaq    32(%rcx), %rax
    cmpq    %r10, %rax
    ja      .Lmm_vec4_check_\@

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    xorl    %eax, %eax              /* k = 0 */
    leaq    (%rdx,%rcx,8), %r11     /* &Y[0][j] */

.Lmm_full_k_\@:
    vbroadcastsd (%rsi,%rax,8), %ymm8

    vmulpd    0(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm0, %ymm0
    vmulpd   32(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm1, %ymm1
    vmulpd   64(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm2, %ymm2
    vmulpd   96(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm3, %ymm3
    vmulpd  128(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm4, %ymm4
    vmulpd  160(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm5, %ymm5
    vmulpd  192(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm6, %ymm6
    vmulpd  224(%r11), %ymm8, %ymm9
    vaddpd    %ymm9, %ymm7, %ymm7

    incq    %rax
    leaq    (%r11,%r10,8), %r11
    cmpq    %r9, %rax
    jb      .Lmm_full_k_\@

    vmovupd %ymm0,   0(%rdi,%rcx,8)
    vmovupd %ymm1,  32(%rdi,%rcx,8)
    vmovupd %ymm2,  64(%rdi,%rcx,8)
    vmovupd %ymm3,  96(%rdi,%rcx,8)
    vmovupd %ymm4, 128(%rdi,%rcx,8)
    vmovupd %ymm5, 160(%rdi,%rcx,8)
    vmovupd %ymm6, 192(%rdi,%rcx,8)
    vmovupd %ymm7, 224(%rdi,%rcx,8)

    addq    $32, %rcx
    jmp     .Lmm_full_check_\@

/* Process groups of four remaining columns. */
.Lmm_vec4_check_\@:
    leaq    4(%rcx), %rax
    cmpq    %r10, %rax
    ja      .Lmm_scalar_check_\@

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    leaq    (%rdx,%rcx,8), %r11

.Lmm_vec4_k_\@:
    vbroadcastsd (%rsi,%rax,8), %ymm8
    vmulpd  (%r11), %ymm8, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0

    incq    %rax
    leaq    (%r11,%r10,8), %r11
    cmpq    %r9, %rax
    jb      .Lmm_vec4_k_\@

    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lmm_vec4_check_\@

/* Handle the final zero to three columns. */
.Lmm_scalar_check_\@:
    cmpq    %r10, %rcx
    jae     .Lmm_row_done_\@

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    leaq    (%rdx,%rcx,8), %r11

.Lmm_scalar_k_\@:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    leaq    (%r11,%r10,8), %r11
    cmpq    %r9, %rax
    jb      .Lmm_scalar_k_\@

    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lmm_scalar_check_\@

.Lmm_row_done_\@:
    leaq    (%rsi,%r9,8), %rsi      /* next X row */
    leaq    (%rdi,%r10,8), %rdi     /* next Z row */
    decq    %r8
    jne     .Lmm_row_\@
.endm


    .p2align 4
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    /* Preserve the dimensions in callee-saved registers. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8,  %rbx              /* nm */

    /* Save all matrix pointers in the local stack frame. */
    movq    %r9, -48(%rbp)          /* E */

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)         /* A */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)         /* B */
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)         /* F */
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)         /* C */
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)         /* D */
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)         /* G */

    /* E[ni][nj] = A[ni][nk] * B[nk][nj]. */
    MATMUL  %r12, %r14, %r13, -56(%rbp), -64(%rbp), -48(%rbp)

    /* F[nj][nl] = C[nj][nm] * D[nm][nl]. */
    MATMUL  %r13, %rbx, %r15, -80(%rbp), -88(%rbp), -72(%rbp)

    /* G[ni][nl] = E[ni][nj] * F[nj][nl]. */
    MATMUL  %r12, %r13, %r15, -48(%rbp), -72(%rbp), -96(%rbp)

    vzeroupper

    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

.section .note.GNU-stack,"",@progbits
