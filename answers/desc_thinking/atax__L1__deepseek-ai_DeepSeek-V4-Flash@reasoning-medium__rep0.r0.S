/* atax: Compute y = A^T * (A * x) */
.globl atax
atax:
    /* Preserve callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12      /* m */
    movq    %rsi, %r13      /* n */
    movq    %rdx, %r14      /* A */
    movq    %rcx, %r15      /* x */
    movq    %r8,  %rbx      /* y */
    movq    %r9,  %rbp      /* tmp */

    /* Set all elements of y to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rsi
    movq    %r13, %rdx
    movq    %rdx, %rcx
    shrq    $2, %rcx        /* number of 4‑element chunks */
    jz      .Lzero_y_scalar_rem

.Lzero_y_vec:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lzero_y_vec

.Lzero_y_scalar_rem:
    movq    %rdx, %rcx
    andq    $3, %rcx
    jz      .Lzero_y_done

.Lzero_y_scalar:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lzero_y_scalar

.Lzero_y_done:

    /* Outer loop over rows i = 0 ... m-1 */
    xorl    %r8d, %r8d      /* i = 0 */
.Lrow_loop:
    cmpq    %r12, %r8
    jge     .Lend

    /* r9 = &A[i*n] */
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r9

    /* ------------------------------------------------- */
    /* Compute tmp[i] = dot(A[i], x)                     */
    /* ------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    $0, %r10        /* j = 0 */
    movq    %r13, %r11
    shrq    $2, %r11        /* n/4 */
    jz      .Ldot_scalar_start

.Ldot_vec_loop:
    vmovupd (%r15,%r10,8), %ymm1   /* x[j..j+3] */
    vmovupd (%r9,%r10,8),  %ymm2   /* A[i*n+j..] */
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    decq    %r11
    jnz     .Ldot_vec_loop

    /* reduce 4 lanes to 1 scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar_start:
    /* scalar remainder */
    movq    %r13, %r11
    jmp     .Ldot_scalar_cond

.Ldot_scalar_loop:
    vmovsd  (%r15,%r10,8), %xmm1
    vmovsd  (%r9,%r10,8),  %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %r10

.Ldot_scalar_cond:
    cmpq    %r11, %r10
    jl      .Ldot_scalar_loop

    vmovsd  %xmm0, (%rbp,%r8,8)   /* tmp[i] = sum */

    /* ------------------------------------------------- */
    /* Update y[j] += A[i][j] * tmp[i]                  */
    /* ------------------------------------------------- */
    vbroadcastsd (%rbp,%r8,8), %ymm1   /* broadcast tmp[i] */
    movq    $0, %r10        /* j = 0 */
    movq    %r13, %r11
    shrq    $2, %r11
    jz      .Lupdate_scalar_start

.Lupdate_vec_loop:
    vmovupd (%r9,%r10,8),  %ymm2   /* A[i][j..] */
    vmulpd  %ymm2, %ymm1, %ymm3    /* * tmp[i] */
    vmovupd (%rbx,%r10,8), %ymm4    /* y[j..] */
    vaddpd  %ymm4, %ymm3, %ymm5
    vmovupd %ymm5, (%rbx,%r10,8)
    addq    $4, %r10
    decq    %r11
    jnz     .Lupdate_vec_loop

.Lupdate_scalar_start:
    movq    %r13, %r11
    jmp     .Lupdate_scalar_cond

.Lupdate_scalar_loop:
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vmovsd  (%rbx,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm5
    vmovsd  %xmm5, (%rbx,%r10,8)
    incq    %r10

.Lupdate_scalar_cond:
    cmpq    %r11, %r10
    jl      .Lupdate_scalar_loop

    /* next row */
    incq    %r8
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
