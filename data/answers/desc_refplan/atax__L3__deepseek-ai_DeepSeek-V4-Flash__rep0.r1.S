/* atax: y = A^T (A x) */
    .text
    .globl  atax
    .type   atax, @function

atax:
    /* Arguments:
       rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */

    /* ------------------------------------------------------------------
       1. Clear y (n doubles)
    */
    xorq    %rax, %rax                    /* j = 0 */
    movq    %rsi, %r10
    andq    $-4, %r10                     /* r11 = n & ~3 */
    je      .Lclear_scalar                /* if n < 4, skip vector loop */

.Lclear_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lclear_vector

.Lclear_scalar:
    cmpq    %rsi, %rax
    jge     .Lloop_rows_init
.Lclear_scalar_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lclear_scalar_loop

.Lloop_rows_init:
    /* rdi already = m, rsi = n */
    movq    %rsi, %r10
    andq    $-4, %r10                     /* r11 = n & ~3 */
    movq    %r10, %r11

    /* rdx = A (current row), r9 = tmp (current output) */

.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ---- a. dot product for this row ---- */
    /* s = sum_{j=0}^{n-1} A[i][j] * x[j] */
    xorq    %rax, %rax                    /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0          /* four partial sums */

    /* vector part */
    cmpq    %r11, %rax
    jge     .Ldot_scalar_init
.Ldot_vector:
    vmovupd (%rdx,%rax,8), %ymm1         /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm2         /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Ldot_vector

    /* reduce four lanes to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* xmm0 now contains the scalar sum */

.Ldot_scalar_init:
    /* scalar loop for leftover columns */
    cmpq    %rsi, %rax
    jge     .Lstore_tmp
.Ldot_scalar_loop:
    vmovsd  (%rdx,%rax,8), %xmm1         /* A[i][j] */
    vmovsd  (%rcx,%rax,8), %xmm2         /* x[j] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ldot_scalar_loop

.Lstore_tmp:
    /* store s to tmp[i] */
    vmovsd  %xmm0, (%r9)

    /* ---- b. update y[j] += A[i][j] * s for all j ---- */
    /* broadcast s to 4 lanes */
    vbroadcastsd (%r9), %ymm3

    xorq    %rax, %rax                    /* j = 0 */

    /* vector part */
    cmpq    %r11, %rax
    jge     .Lupdate_scalar_init
.Lupdate_vector:
    vmovupd (%rdx,%rax,8), %ymm4         /* A[i][j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4          /* * s */
    vmovupd (%r8,%rax,8), %ymm5          /* y[j..j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lupdate_vector

.Lupdate_scalar_init:
    cmpq    %rsi, %rax
    jge     .Lrow_next

.Lupdate_scalar_loop:
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4          /* s from xmm3 low */
    vmovsd  (%r8,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lupdate_scalar_loop

.Lrow_next:
    /* advance pointers */
    leaq    (%rdx,%rsi,8), %rdx          /* next row */
    addq    $8, %r9                      /* next tmp element */
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   atax, .-atax
