/* =========================================================================
   bicg(long m, long n, const double *A, double *s, double *q,
        const double *p, const double *r)

   A : n x m matrix, row-major  A[i*m + j]
   s : m elements   s[j] = sum_i A[i][j] * r[i]      (s = A^T * r)
   q : n elements   q[i] = sum_j A[i][j] * p[j]      (q = A  * p)

   System V AMD64 ABI:  rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r

   Single streaming pass over A: rows outer, columns inner, with a 4-double
   AVX inner loop and a scalar tail.  s is zeroed once and then accumulated
   over rows; q is reduced once per row.
   ========================================================================= */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* the 7th argument lives at 8(%rsp); read it before touching stack */
        movq    8(%rsp), %r11              /* r11 = const double *r */

        /* ---------------- zero s[0 .. m-1] ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10                 /* column index k */
        movq    %rdi, %rax
        shrq    $2, %rax                   /* chunks of 4 doubles */
        jz      .Ls_tail
        .p2align 4
.Ls_vec:
        vmovupd %ymm0, (%rcx,%r10,8)
        addq    $4, %r10
        decq    %rax
        jnz     .Ls_vec
.Ls_tail:
        cmpq    %rdi, %r10
        jae     .Ls_done
        .p2align 4
.Ls_tail_loop:
        vmovsd  %xmm0, (%rcx,%r10,8)
        addq    $1, %r10
        cmpq    %rdi, %r10
        jb      .Ls_tail_loop
.Ls_done:

        /* ================= row loop  (exactly n iterations) ================= */
        .p2align 4
.Lrow:
        /* ymm3 = r[i] broadcast to 4 lanes */
        vbroadcastsd (%r11), %ymm3
        addq    $8, %r11

        /* q accumulators: 4 vector ones + 1 for leftover vector chunks,
           and one scalar one for the tail columns */
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %xmm8, %xmm8, %xmm8

        xorq    %r10, %r10                 /* j = 0 */

        /* ---- main block: (m >> 4) groups of 16 columns = 4 chunks ---- */
        movq    %rdi, %rax
        shrq    $4, %rax
        jz      .Lrem
        .p2align 4
.Lgrp:
        /* --- columns j+0 .. j+3 --- */
        vmovupd         (%rdx,%r10,8), %ymm0        /* A chunk */
        vmovupd         (%rcx,%r10,8), %ymm1        /* s chunk */
        vmovupd         (%r9,%r10,8),  %ymm2        /* p chunk */
        vmulpd  %ymm3, %ymm0, %ymm9                 /* A * r[i] */
        vaddpd  %ymm9, %ymm1, %ymm1                 /* s + A*r[i] */
        vmovupd %ymm1,         (%rcx,%r10,8)
        vmulpd  %ymm2, %ymm0, %ymm9                 /* A * p */
        vaddpd  %ymm9, %ymm4, %ymm4

        /* --- columns j+4 .. j+7 --- */
        vmovupd         32(%rdx,%r10,8), %ymm0
        vmovupd         32(%rcx,%r10,8), %ymm1
        vmovupd         32(%r9,%r10,8),  %ymm2
        vmulpd  %ymm3, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1,         32(%rcx,%r10,8)
        vmulpd  %ymm2, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5

        /* --- columns j+8 .. j+11 --- */
        vmovupd         64(%rdx,%r10,8), %ymm0
        vmovupd         64(%rcx,%r10,8), %ymm1
        vmovupd         64(%r9,%r10,8),  %ymm2
        vmulpd  %ymm3, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1,         64(%rcx,%r10,8)
        vmulpd  %ymm2, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6

        /* --- columns j+12 .. j+15 --- */
        vmovupd         96(%rdx,%r10,8), %ymm0
        vmovupd         96(%rcx,%r10,8), %ymm1
        vmovupd         96(%r9,%r10,8),  %ymm2
        vmulpd  %ymm3, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1,         96(%rcx,%r10,8)
        vmulpd  %ymm2, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7

        addq    $16, %r10
        decq    %rax
        jnz     .Lgrp

        /* ---- leftover 4-double chunks: (m >> 2) & 3 of them ---- */
.Lrem:
        movq    %rdi, %rax
        shrq    $2, %rax
        andq    $3, %rax
        jz      .Ltail
        .p2align 4
.Lrem_loop:
        vmovupd         (%rdx,%r10,8), %ymm0
        vmovupd         (%rcx,%r10,8), %ymm1
        vmovupd         (%r9,%r10,8),  %ymm2
        vmulpd  %ymm3, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1,         (%rcx,%r10,8)
        vmulpd  %ymm2, %ymm0, %ymm9
        vaddpd  %ymm9, %ymm10, %ymm10

        addq    $4, %r10
        decq    %rax
        jnz     .Lrem_loop

        /* ---- scalar tail: remaining m & 3 columns ---- */
.Ltail:
        cmpq    %rdi, %r10
        jae     .Lreduce
        .p2align 4
.Ltail_loop:
        vmovsd  (%rdx,%r10,8), %xmm0
        vmovsd  (%rcx,%r10,8), %xmm1
        vmovsd  (%r9,%r10,8),  %xmm2
        vmulsd  %xmm3, %xmm0, %xmm9          /* A[j] * r[i] */
        vaddsd  %xmm9, %xmm1, %xmm1          /* s[j] += A[j]*r[i] */
        vmovsd  %xmm1, (%rcx,%r10,8)
        vmulsd  %xmm2, %xmm0, %xmm9          /* A[j] * p[j] */
        vaddsd  %xmm9, %xmm8, %xmm8

        addq    $1, %r10
        cmpq    %rdi, %r10
        jb      .Ltail_loop

        /* ---- reduce the row's q accumulator and store q[i] ---- */
.Lreduce:
        vaddpd          %ymm5, %ymm4, %ymm4
        vaddpd          %ymm7, %ymm6, %ymm6
        vaddpd          %ymm10, %ymm4, %ymm4
        vaddpd          %ymm6, %ymm4, %ymm4          /* lane-wise totals */
        vextractf128    $1, %ymm4, %xmm9
        vaddpd          %xmm9, %xmm4, %xmm4
        vpermilpd       $1, %xmm4, %xmm9
        vaddpd          %xmm9, %xmm4, %xmm4
        vaddsd          %xmm8, %xmm4, %xmm4          /* + scalar tail */
        vmovsd          %xmm4, (%r8)                 /* q[i] */
        addq    $8, %r8

        /* ---- next row: A += 8*m  (q and r pointers already advanced) ---- */
        leaq    (%rdx,%rdi,8), %rdx
        decq    %rsi
        jnz     .Lrow

        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
