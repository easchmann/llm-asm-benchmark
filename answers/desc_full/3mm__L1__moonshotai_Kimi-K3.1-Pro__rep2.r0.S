    .text
    .globl mm3
    .type mm3, @function

/*
 * Inline matrix multiplication:
 *   out[rows][cols] = left[rows][inner] * right[inner][cols]
 *
 * The arguments are frame-pointer offsets of the corresponding saved
 * dimensions and pointers.  Four columns are processed per AVX vector,
 * with a scalar tail for the remaining columns.
 */
    .macro MATMUL rows, inner, cols, out, left, right
    movq    \out(%rbp), %r8          /* current output row */
    movq    \left(%rbp), %r9         /* current left-hand row */
    movq    \rows(%rbp), %r11        /* number of rows remaining */
    movq    \cols(%rbp), %rdi
    movq    %rdi, %rsi
    shlq    $3, %rsi                 /* output/right row size in bytes */
    movq    %rdi, %rdx
    andq    $-4, %rdx
    shlq    $3, %rdx                 /* byte end of the vector part */

    testq   %r11, %r11
    jz      .Lmm3_done\@

.Lmm3_row\@:
    /* k = 0: initialize the output row, avoiding a separate zeroing pass. */
    vbroadcastsd (%r9), %ymm0
    movq    \right(%rbp), %r10       /* current right-hand row */
    xorl    %ecx, %ecx               /* byte column offset */

.Lmm3_init_vec\@:
    cmpq    %rdx, %rcx
    jae     .Lmm3_init_scalar\@
    vmovupd (%r10,%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rcx)
    addq    $32, %rcx
    jmp     .Lmm3_init_vec\@

.Lmm3_init_scalar\@:
    cmpq    %rsi, %rcx
    jae     .Lmm3_init_done\@
    vmulsd  (%r10,%rcx), %xmm0, %xmm1
    vmovsd  %xmm1, (%r8,%rcx)
    addq    $8, %rcx
    jmp     .Lmm3_init_scalar\@

.Lmm3_init_done\@:
    movq    $1, %rax                 /* k */
    cmpq    \inner(%rbp), %rax
    jae     .Lmm3_row_done\@

.Lmm3_kloop\@:
    vbroadcastsd (%r9,%rax,8), %ymm0
    addq    %rsi, %r10               /* advance to right[k] */
    xorl    %ecx, %ecx

.Lmm3_kvec\@:
    cmpq    %rdx, %rcx
    jae     .Lmm3_kscalar\@
    vmovupd (%r10,%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rcx), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rcx)
    addq    $32, %rcx
    jmp     .Lmm3_kvec\@

.Lmm3_kscalar\@:
    cmpq    %rsi, %rcx
    jae     .Lmm3_kdone\@
    vmulsd  (%r10,%rcx), %xmm0, %xmm1
    vaddsd  (%r8,%rcx), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rcx)
    addq    $8, %rcx
    jmp     .Lmm3_kscalar\@

.Lmm3_kdone\@:
    incq    %rax
    cmpq    \inner(%rbp), %rax
    jb      .Lmm3_kloop\@

.Lmm3_row_done\@:
    movq    \inner(%rbp), %rax
    shlq    $3, %rax
    addq    %rax, %r9                /* next left-hand row */
    addq    %rsi, %r8                /* next output row */
    decq    %r11
    jnz     .Lmm3_row\@

.Lmm3_done\@:
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp

    /* Save register arguments. */
    movq    %rdi, -8(%rbp)           /* ni */
    movq    %rsi, -16(%rbp)          /* nj */
    movq    %rdx, -24(%rbp)          /* nk */
    movq    %rcx, -32(%rbp)          /* nl */
    movq    %r8,  -40(%rbp)          /* nm */
    movq    %r9,  -48(%rbp)          /* E */

    /* Save arguments passed on the caller's stack. */
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)          /* A */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)          /* B */
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)          /* F */
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)          /* C */
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)          /* D */
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)          /* G */

    /* E[ni][nj] = A[ni][nk] * B[nk][nj]. */
    MATMUL  -8, -24, -16, -48, -56, -64

    /* F[nj][nl] = C[nj][nm] * D[nm][nl]. */
    MATMUL  -16, -40, -32, -72, -80, -88

    /* G[ni][nl] = E[ni][nj] * F[nj][nl]. */
    MATMUL  -8, -16, -32, -96, -48, -72

    vzeroupper
    leave
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
