/*  void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp,
 *          const double *A, const double *B,
 *          const double *C, double *D)
 *
 *  x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *
 *  Only AVX (256-bit) SIMD is used and only plain vh=add / vh=mul operations,
 *  so every product is rounded by itself before being added, exactly as a
 *  scalar "s += A*B" accumulation / "beta*D + s" evaluation would do.
 */

        .text
        .globl  mm2
        .type   mm2, @function

mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

/*  %rdi = ni,  %rsi = nj,  %rdx = nk,  %rcx = nl,
 *  %xmm0 = alpha,  %xmm1 = beta,
 *  %r8 = tmp,  %r9 = A,
 *  56(%rsp) = B,  64(%rsp) = C,  72(%rsp) = D
 */

        /* ymm0 = alpha in all 4 lanes, ymm1 = beta in all 4 lanes */
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0
        vmovddup        %xmm1, %xmm1
        vinsertf128     $1, %xmm1, %ymm1, %ymm1

/* =====================================================================
 *   Step 1 :  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 * ===================================================================== */

        movq    %rdi, %rbx              /* rows left                 */
        movq    %r8,  %rbp              /* current tmp row           */
        movq    %r9,  %r15              /* current A row             */

.Lrow1:
        movq    56(%rsp), %r13          /* B column base             */
        movq    %rbp, %r10              /* write pointer in tmp row  */
        movq    %rsi, %r14              /* columns left in the row   */

        /* ---- 16 columns at a time (4 ymm accumulators) ---- */
.Lb16_1:
        cmpq    $16, %r14
        jb      .Lb4_1

        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10

        movq    %r15, %rax              /* A[i][k]                   */
        movq    %r13, %r11              /* B[k][j0]                  */
        movq    %rdx, %r12              /* k counter                 */

.Lk16_1:
        vmovsd   (%rax), %xmm3
        vmovddup %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3

        vmulpd  0(%r11),   %ymm3, %ymm5
        vaddpd  %ymm5, %ymm7,  %ymm7
        vmulpd  32(%r11),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm8,  %ymm8
        vmulpd  64(%r11),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm9,  %ymm9
        vmulpd  96(%r11),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm10, %ymm10

        addq    $8, %rax
        leaq    (%r11,%rsi,8), %r11
        decq    %r12
        jnz     .Lk16_1

        vmulpd  %ymm0, %ymm7,  %ymm7
        vmulpd  %ymm0, %ymm8,  %ymm8
        vmulpd  %ymm0, %ymm9,  %ymm9
        vmulpd  %ymm0, %ymm10, %ymm10
        vmovupd %ymm7,       (%r10)
        vmovupd %ymm8,     32(%r10)
        vmovupd %ymm9,     64(%r10)
        vmovupd %ymm10,    96(%r10)

        addq    $128, %r10
        addq    $128, %r13
        subq    $16, %r14
        jmp     .Lb16_1

        /* ---- 4 columns at a time ---- */
.Lb4_1:
        cmpq    $4, %r14
        jb      .Lb1_1

        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %r15, %rax
        movq    %r13, %r11
        movq    %rdx, %r12

.Lk4_1:
        vmovsd   (%rax), %xmm3
        vmovddup %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3

        vmulpd  (%r11), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7

        addq    $8, %rax
        leaq    (%r11,%rsi,8), %r11
        decq    %r12
        jnz     .Lk4_1

        vmulpd  %ymm0, %ymm7, %ymm7
        vmovupd %ymm7, (%r10)

        addq    $32, %r10
        addq    $32, %r13
        subq    $4, %r14
        jmp     .Lb4_1

        /* ---- scalar tail (< 4 columns) ---- */
.Lb1_1:
        testq   %r14, %r14
        jz      .Ldone1

        vxorpd  %xmm7, %xmm7, %xmm7

        movq    %r15, %rax
        movq    %r13, %r11
        movq    %rdx, %r12

.Lk1_1:
        vmovsd  (%rax), %xmm3
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7

        addq    $8, %rax
        leaq    (%r11,%rsi,8), %r11
        decq    %r12
        jnz     .Lk1_1

        vmulsd  %xmm7, %xmm0, %xmm7
        vmovsd  %xmm7, (%r10)

        addq    $8, %r10
        addq    $8, %r13
        decq    %r14
        jmp     .Lb1_1

.Ldone1:
        leaq    (%rbp,%rsi,8), %rbp     /* next tmp row              */
        leaq    (%r15,%rdx,8), %r15     /* next A row                */
        decq    %rbx
        jnz     .Lrow1

/* =====================================================================
 *   Step 2 :  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 * ===================================================================== */

        movq    %rdi, %rbx              /* rows left                 */
        movq    %r8,  %r15              /* current tmp row           */
        movq    72(%rsp), %rbp          /* current D row             */

.Lrow2:
        movq    64(%rsp), %r13          /* C column base             */
        movq    %rbp, %r10              /* write pointer in D row    */
        movq    %rcx, %r14              /* columns left in the row   */

        /* ---- 16 columns at a time ---- */
.Lb16_2:
        cmpq    $16, %r14
        jb      .Lb4_2

        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10

        movq    %r15, %rax              /* tmp[i][k]                 */
        movq    %r13, %r11              /* C[k][j0]                  */
        movq    %rdx, %r12              /* k counter                 */

.Lk16_2:
        vmovsd   (%rax), %xmm3
        vmovddup %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3

        vmulpd  0(%r11),   %ymm3, %ymm5
        vaddpd  %ymm5, %ymm7,  %ymm7
        vmulpd  32(%r11),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm8,  %ymm8
        vmulpd  64(%r11),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm9,  %ymm9
        vmulpd  96(%r11),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm10, %ymm10

        addq    $8, %rax
        leaq    (%r11,%rcx,8), %r11
        decq    %r12
        jnz     .Lk16_2

        /* D = beta * D + s   (multiply first, then add) */
        vmovupd (%r10),     %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, (%r10)
        vmovupd 32(%r10),   %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm8, %ymm8
        vmovupd %ymm8, 32(%r10)
        vmovupd 64(%r10),   %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm9, %ymm9
        vmovupd %ymm9, 64(%r10)
        vmovupd 96(%r10),   %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm10, %ymm10
        vmovupd %ymm10, 96(%r10)

        addq    $128, %r10
        addq    $128, %r13
        subq    $16, %r14
        jmp     .Lb16_2

        /* ---- 4 columns at a time ---- */
.Lb4_2:
        cmpq    $4, %r14
        jb      .Lb1_2

        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %r15, %rax
        movq    %r13, %r11
        movq    %rdx, %r12

.Lk4_2:
        vmovsd   (%rax), %xmm3
        vmovddup %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3

        vmulpd  (%r11), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7

        addq    $8, %rax
        leaq    (%r11,%rcx,8), %r11
        decq    %r12
        jnz     .Lk4_2

        vmovupd (%r10), %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, (%r10)

        addq    $32, %r10
        addq    $32, %r13
        subq    $4, %r14
        jmp     .Lb4_2

        /* ---- scalar tail (< 4 columns) ---- */
.Lb1_2:
        testq   %r14, %r14
        jz      .Ldone2

        vxorpd  %xmm7, %xmm7, %xmm7

        movq    %r15, %rax
        movq    %r13, %r11
        movq    %rdx, %r12

.Lk1_2:
        vmovsd  (%rax), %xmm3
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7

        addq    $8, %rax
        leaq    (%r11,%rcx,8), %r11
        decq    %r12
        jnz     .Lk1_2

        vmovsd  (%r10), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7
        vmovsd  %xmm7, (%r10)

        addq    $8, %r10
        addq    $8, %r13
        decq    %r14
        jmp     .Lb1_2

.Ldone2:
        leaq    (%r15,%rsi,8), %r15     /* next tmp row              */
        leaq    (%rbp,%rcx,8), %rbp     /* next D row                */
        decq    %rbx
        jnz     .Lrow2

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
