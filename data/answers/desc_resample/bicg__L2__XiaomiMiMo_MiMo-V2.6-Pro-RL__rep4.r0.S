/*
 *  void bicg(long m, long n, const double *A,
 *            double *s, double *q, const double *p, const double *r);
 *
 *  Computes   s = A^T * r   (length m)
 *             q = A   * p   (length n)
 *
 *  A is an n x m matrix, row major:  A[i][j] == A[i*m + j]
 *  s, p have m elements;  q, r have n elements.
 *  s and q are outputs only (their previous contents are meaningless).
 *  No two arrays overlap.  m, n >= 1.
 *
 *  Both results are produced in one row-major sweep over A:
 *
 *      q[i]  = sum_j A[i][j] * p[j]
 *      s[j] += A[i][j] * r[i]
 *
 *  Rows are processed in pairs so that 's' is only loaded/stored once for
 *  every two rows.  Columns are handled in 8-element blocks with 2 YMM
 *  vectors per row; remainders are handled with 4 / 2 / 1 element tails
 *  (upper lanes of the vector operands are zeroed, so the wide FMAs cannot
 *  touch anything outside the real tail).
 *
 *  Hot path: AVX2 + FMA3 (used when CPUID / XGETBV say it is safe).
 *  Fallback: plain SSE2 doubles (always available on x86-64).
 *
 *  No other function is called.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg,@function
bicg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* 9th argument lives at 56(%rsp) here (6 pushes + return address).
           CPUID only clobbers rax, rbx, rcx, rdx, so the arguments can be
           moved into safe registers before the feature test.            */
        movq    %rdx, %r12              /* A  */
        movq    %rcx, %r13              /* s  */
        movq    %r9,  %r14              /* p  */
        movq    56(%rsp), %r15          /* r  */
        movq    %rdi, %rbp              /* m  */
        /* %rsi = n, %r8 = q survive the CPUID sequence */

        /* ---------------- ISA detection ---------------- */
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax                /* need leaf 7 for the AVX2 bit */
        jb      .Lsse2
        movl    $1, %eax
        cpuid
        movl    %ecx, %edx
        andl    $0x18001000, %edx       /* FMA(12)|OSXSAVE(27)|AVX(28) */
        cmpl    $0x18001000, %edx
        jne     .Lsse2
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax              /* XMM + YMM state must be enabled */
        cmpl    $0x6, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 */
        jz      .Lsse2

        /* ================ AVX2 + FMA3 path ================ */
        movq    %r8, %rbx               /* q */
        leaq    (,%rbp,8), %r9          /* byte stride of one row */

        /* ---------- s[0..m) = 0 ---------- */
        xorq    %rdx, %rdx
        movq    %rbp, %rax
        shrq    $3, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %rax, %rax
        jz      .Lz_no8
        .p2align 4
.Lz8:
        vmovupd %ymm0,   0(%r13,%rdx)
        vmovupd %ymm0,  32(%r13,%rdx)
        addq    $64, %rdx
        decq    %rax
        jnz     .Lz8
.Lz_no8:
        movq    %rbp, %rax
        andq    $7, %rax
        testq   %rax, %rax
        jz      .Lz_done
.Lz1:
        vmovsd  %xmm0,   0(%r13,%rdx)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lz1
.Lz_done:

        /* ---------- two rows at a time ---------- */
        movq    %rsi, %rdi
        shrq    $1, %rdi                /* number of row pairs */
        testq   %rdi, %rdi
        jz      .Lpair_done

        .p2align 4
.Lpair_loop:
        leaq    (%r12,%r9), %rcx        /* row i+1 */
        vbroadcastsd  0(%r15), %ymm14   /* r[i]   */
        vbroadcastsd  8(%r15), %ymm15   /* r[i+1] */

        vxorpd  %ymm8,  %ymm8,  %ymm8   /* q[i]   accumulators */
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10  /* q[i+1] accumulators */
        vxorpd  %ymm11, %ymm11, %ymm11

        movq    %rbp, %r10
        shrq    $3, %r10                /* # of 8 column blocks */
        movq    %rbp, %r11
        andq    $7, %r11                /* remaining columns */
        xorq    %rdx, %rdx

        testq   %r10, %r10
        jz      .Lpp_no8
        .p2align 4
.Lpp8:
        vmovupd   0(%r12,%rdx), %ymm0
        vmovupd  32(%r12,%rdx), %ymm1
        vmovupd   0(%rcx,%rdx), %ymm2
        vmovupd  32(%rcx,%rdx), %ymm3
        vmovupd   0(%r14,%rdx), %ymm4
        vmovupd  32(%r14,%rdx), %ymm5
        vmovupd   0(%r13,%rdx), %ymm6
        vmovupd  32(%r13,%rdx), %ymm7

        vfmadd231pd %ymm4, %ymm0,  %ymm8
        vfmadd231pd %ymm5, %ymm1,  %ymm9
        vfmadd231pd %ymm4, %ymm2,  %ymm10
        vfmadd231pd %ymm5, %ymm3,  %ymm11

        vfmadd231pd %ymm14, %ymm0, %ymm6
        vfmadd231pd %ymm14, %ymm1, %ymm7
        vfmadd231pd %ymm15, %ymm2, %ymm6
        vfmadd231pd %ymm15, %ymm3, %ymm7

        vmovupd %ymm6,   0(%r13,%rdx)
        vmovupd %ymm7,  32(%r13,%rdx)

        addq    $64, %rdx
        decq    %r10
        jnz     .Lpp8
.Lpp_no8:
        /* 4 column tail (full YMM) */
        testq   $4, %r11
        jz      .Lpp_no4
        vmovupd   0(%r12,%rdx), %ymm0
        vmovupd   0(%rcx,%rdx), %ymm2
        vmovupd   0(%r14,%rdx), %ymm4
        vmovupd   0(%r13,%rdx), %ymm6
        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm4,  %ymm2, %ymm10
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vfmadd231pd %ymm15, %ymm2, %ymm6
        vmovupd %ymm6, 0(%r13,%rdx)
        addq    $32, %rdx
.Lpp_no4:
        /* 2 column tail (upper lanes of the operands are zero) */
        testq   $2, %r11
        jz      .Lpp_no2
        vmovupd   (%r12,%rdx), %xmm0
        vmovupd   (%rcx,%rdx), %xmm2
        vmovupd   (%r14,%rdx), %xmm4
        vmovupd   (%r13,%rdx), %xmm6
        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm4,  %ymm2, %ymm10
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vfmadd231pd %ymm15, %ymm2, %ymm6
        vmovupd %xmm6, (%r13,%rdx)      /* only 16 bytes are really there */
        addq    $16, %rdx
.Lpp_no2:
        /* 1 column tail */
        testq   $1, %r11
        jz      .Lpp_no1
        vmovsd    (%r12,%rdx), %xmm0
        vmovsd    (%rcx,%rdx), %xmm2
        vmovsd    (%r14,%rdx), %xmm4
        vmovsd    (%r13,%rdx), %xmm6
        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm4,  %ymm2, %ymm10
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vfmadd231pd %ymm15, %ymm2, %ymm6
        vmovsd  %xmm6, (%r13,%rdx)      /* only 8 bytes are really there */
.Lpp_no1:

        /* q[i] = horizontal sum of (ymm8 + ymm9) */
        vaddpd       %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm0
        vaddpd       %xmm0, %xmm8, %xmm8
        vpermilpd    $1, %xmm8, %xmm0
        vaddsd       %xmm0, %xmm8, %xmm8
        vmovsd       %xmm8, 0(%rbx)

        /* q[i+1] = horizontal sum of (ymm10 + ymm11) */
        vaddpd       %ymm11, %ymm10, %ymm10
        vextractf128 $1, %ymm10, %xmm0
        vaddpd       %xmm0, %xmm10, %xmm10
        vpermilpd    $1, %xmm10, %xmm0
        vaddsd       %xmm0, %xmm10, %xmm10
        vmovsd       %xmm10, 8(%rbx)

        addq    $16, %rbx               /* q += 2           */
        addq    $16, %r15               /* r += 2           */
        leaq    (%r12,%r9,2), %r12      /* A += 2 rows      */
        decq    %rdi
        jnz     .Lpair_loop
.Lpair_done:

        /* ---------- possible odd last row (n is odd) ---------- */
        testq   $1, %rsi
        jz      .Lavx_done

        vbroadcastsd  0(%r15), %ymm14
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9

        movq    %rbp, %r10
        shrq    $3, %r10
        movq    %rbp, %r11
        andq    $7, %r11
        xorq    %rdx, %rdx

        testq   %r10, %r10
        jz      .Lsp_no8
        .p2align 4
.Lsp8:
        vmovupd   0(%r12,%rdx), %ymm0
        vmovupd  32(%r12,%rdx), %ymm1
        vmovupd   0(%r14,%rdx), %ymm4
        vmovupd  32(%r14,%rdx), %ymm5
        vmovupd   0(%r13,%rdx), %ymm6
        vmovupd  32(%r13,%rdx), %ymm7

        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm5,  %ymm1, %ymm9
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vfmadd231pd %ymm14, %ymm1, %ymm7

        vmovupd %ymm6,   0(%r13,%rdx)
        vmovupd %ymm7,  32(%r13,%rdx)

        addq    $64, %rdx
        decq    %r10
        jnz     .Lsp8
.Lsp_no8:
        testq   $4, %r11
        jz      .Lsp_no4
        vmovupd   0(%r12,%rdx), %ymm0
        vmovupd   0(%r14,%rdx), %ymm4
        vmovupd   0(%r13,%rdx), %ymm6
        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vmovupd %ymm6, 0(%r13,%rdx)
        addq    $32, %rdx
.Lsp_no4:
        testq   $2, %r11
        jz      .Lsp_no2
        vmovupd   (%r12,%rdx), %xmm0
        vmovupd   (%r14,%rdx), %xmm4
        vmovupd   (%r13,%rdx), %xmm6
        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vmovupd %xmm6, (%r13,%rdx)
        addq    $16, %rdx
.Lsp_no2:
        testq   $1, %r11
        jz      .Lsp_no1
        vmovsd    (%r12,%rdx), %xmm0
        vmovsd    (%r14,%rdx), %xmm4
        vmovsd    (%r13,%rdx), %xmm6
        vfmadd231pd %ymm4,  %ymm0, %ymm8
        vfmadd231pd %ymm14, %ymm0, %ymm6
        vmovsd  %xmm6, (%r13,%rdx)
.Lsp_no1:

        vaddpd       %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm0
        vaddpd       %xmm0, %xmm8, %xmm8
        vpermilpd    $1, %xmm8, %xmm0
        vaddsd       %xmm0, %xmm8, %xmm8
        vmovsd       %xmm8, 0(%rbx)

.Lavx_done:
        vzeroupper
        jmp     .Lepilogue

        /* ================= SSE2 fallback ================= */
        .p2align 4
.Lsse2:
        movq    %r8, %rbx               /* q */
        leaq    (,%rbp,8), %r9          /* row stride in bytes */

        /* s[0..m) = 0 */
        movq    %rbp, %rax
        shrq    $1, %rax
        xorpd   %xmm0, %xmm0
        xorq    %rdx, %rdx
        testq   %rax, %rax
        jz      .Lsz_no2
.Lsz2:
        movupd  %xmm0, 0(%r13,%rdx)
        addq    $16, %rdx
        decq    %rax
        jnz     .Lsz2
.Lsz_no2:
        testq   $1, %rbp
        jz      .Lsz_done
        movsd   %xmm0, 0(%r13,%rdx)
.Lsz_done:

        movq    %rsi, %rdi              /* row counter */
        testq   %rdi, %rdi
        jz      .Lepilogue
        .p2align 4
.Ls_row:
        movsd   (%r15), %xmm3           /* r[i] */
        xorpd   %xmm0, %xmm0            /* q[i] */
        xorq    %rdx, %rdx
        movq    %rbp, %rax              /* column counter */
        .p2align 4
.Ls_col:
        movsd   (%r12,%rdx), %xmm1      /* A[i][j] */
        movsd   (%r14,%rdx), %xmm2      /* p[j]    */
        mulsd   %xmm1, %xmm2            /* A[i][j]*p[j] */
        addsd   %xmm2, %xmm0            /* q accumulator */

        movsd   (%r13,%rdx), %xmm2      /* s[j] */
        mulsd   %xmm3, %xmm1            /* A[i][j]*r[i] */
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%r13,%rdx)

        addq    $8, %rdx
        decq    %rax
        jnz     .Ls_col

        movsd   %xmm0, (%rbx)           /* q[i] = accumulator */
        addq    $8, %rbx
        addq    $8, %r15
        addq    %r9, %r12               /* next row */
        decq    %rdi
        jnz     .Ls_row

        .p2align 4
.Lepilogue:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
