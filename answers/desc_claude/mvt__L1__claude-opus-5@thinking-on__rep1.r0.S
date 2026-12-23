/* mvt: fused row-wise matrix-vector products
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   x1[i] += sum_j A[i][j]*y_1[j]        (row dot products)
 *   x2[i] += sum_j A[j][i]*y_2[j]        (column dot products)
 *
 * Both are computed in a single pass over A: for row i we do
 *   acc    += A[i][*] . y_1[*]        -> x1[i]
 *   x2[*]  += A[i][*] * y_2[i]        (axpy)
 *
 * SysV args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10              /* n (elements per row)            */
    xorq    %r11, %r11              /* i = 0                           */
    movq    %r9,  %rbx              /* row pointer = A                 */

    /* ------------------------------------------------------------- */
.Louter:
    vbroadcastsd (%r8,%r11,8), %ymm7    /* ymm7 = y_2[i] (all lanes)   */
    vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 = 0                    */
    vxorpd  %ymm1, %ymm1, %ymm1         /* acc1 = 0                    */
    xorq    %rax, %rax                  /* j = 0                       */

    /* ---- 8 doubles per iteration -------------------------------- */
    movq    %r10, %r12
    andq    $-8,  %r12                  /* limit8 = n & ~7             */
    jmp     .Lcheck8
    .align  16
.Lloop8:
    vmovupd (%rbx,%rax,8),   %ymm2      /* A[i][j..j+3]                */
    vmovupd 32(%rbx,%rax,8), %ymm3      /* A[i][j+4..j+7]              */
    vmovupd (%rcx,%rax,8),   %ymm4      /* y_1[j..j+3]                 */
    vmovupd 32(%rcx,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm2, %ymm2         /* A * y_2[i]                  */
    vmulpd  %ymm7, %ymm3, %ymm3
    vaddpd  (%rdx,%rax,8),   %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    addq    $8, %rax
.Lcheck8:
    cmpq    %r12, %rax
    jl      .Lloop8

    /* ---- 4 doubles per iteration -------------------------------- */
    movq    %r10, %r12
    andq    $-4,  %r12                  /* limit4 = n & ~3             */
    jmp     .Lcheck4
    .align  16
.Lloop4:
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
.Lcheck4:
    cmpq    %r12, %rax
    jl      .Lloop4

    /* ---- horizontal reduction of the dot-product accumulators --- */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* xmm0 = scalar accumulator   */

    /* ---- scalar remainder --------------------------------------- */
    cmpq    %r10, %rax
    jge     .Ltailend
    .align  16
.Ltail:
    vmovsd  (%rbx,%rax,8), %xmm2        /* A[i][j]                     */
    vmovsd  (%rcx,%rax,8), %xmm3        /* y_1[j]                      */
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm2, %xmm2         /* A[i][j] * y_2[i]            */
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    cmpq    %r10, %rax
    jl      .Ltail

.Ltailend:
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0 /* x1[i] += acc                */
    vmovsd  %xmm0, (%rsi,%r11,8)

    leaq    (%rbx,%r10,8), %rbx         /* advance to next row         */
    incq    %r11
    cmpq    %r10, %r11
    jl      .Louter

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
