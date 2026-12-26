/*  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is n x m, row-major:  A[i*m + j]
 *
 *      s[j] = sum_i A[i][j] * r[i]      (s = A^T * r)
 *      q[i] = sum_j A[i][j] * p[j]      (q = A   * p)
 *
 *  Implementation notes
 *  --------------------
 *  The loops are tiled over columns: for a block of 16 consecutive
 *  columns the 16 accumulators for s[] and the 16 constants p[] are kept
 *  in ymm registers while all n rows of that column block are traversed.
 *  Each row therefore reads only 16 doubles of A, and s[] is written once
 *  per column and never read, so the traffic is dominated by the single
 *  pass over A.  The partial dot products are added into q[] (which is
 *  cleared first).  Columns left over at the end (m % 16) are handled by
 *  a scalar tail loop.
 */

        .file   "bicg.S"
        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        /* System V AMD64:
           rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r */
        movq    8(%rsp), %r10           /* r */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = m (fixed)        */
        movq    %rsi, %rbp              /* rbp = n (fixed)        */
        movq    %rcx, %r12              /* r12 = s (fixed)        */
        movq    %r8,  %r13              /* r13 = q (fixed)        */
        movq    %r9,  %r14              /* r14 = p (fixed)        */
        movq    %r10, %r15              /* r15 = r (fixed)        */
        movq    %rdx, %rdi              /* rdi = A (fixed)        */

        movq    %rbx, %rax
        shlq    $3, %rax                /* rax = bytes per row of A */

        /* ---------------- q = 0 (accumulated over column blocks) ------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rdx              /* q                        */
        movq    %rbp, %r11              /* n                        */
        andq    $-4, %r11               /* vectors of 4 doubles     */
        jz      .Lq_scalar
        xorl    %ecx, %ecx
.Lq_vec:
        vmovupd %ymm0, (%rdx,%rcx,8)
        addq    $4, %rcx
        cmpq    %rcx, %r11
        ja      .Lq_vec
.Lq_scalar:
        cmpq    %rbp, %r11
        jae     .Lq_done
        vmovsd  %xmm0, (%rdx,%r11,8)
        incq    %r11
        jmp     .Lq_scalar
.Lq_done:

        /* ---------------- main loop over 16-wide column blocks --------- */
        movq    %rbx, %r11
        shrq    $4, %r11                /* number of full blocks    */
        movq    %rbx, %r8
        andq    $-16, %r8               /* r8 = j0 = m & ~15        */
        testq   %r11, %r11
        jz      .Ltail

.Lblock:
        /* p[j0..j0+15] stays in ymm8..ymm11 for the whole block */
        vmovupd  (%r14,%r8,8),   %ymm8
        vmovupd  32(%r14,%r8,8), %ymm9
        vmovupd  64(%r14,%r8,8), %ymm10
        vmovupd  96(%r14,%r8,8), %ymm11

        vxorpd  %ymm3,  %ymm3,  %ymm3   /* dot acc 0       */
        vxorpd  %ymm12, %ymm12, %ymm12  /* dot acc 1       */
        vxorpd  %ymm4,  %ymm4,  %ymm4   /* s acc, col 0-3  */
        vxorpd  %ymm5,  %ymm5,  %ymm5   /* s acc, col 4-7  */
        vxorpd  %ymm6,  %ymm6,  %ymm6   /* s acc, col 8-11 */
        vxorpd  %ymm7,  %ymm7,  %ymm7   /* s acc, col 12-15*/

        movq    %rdi, %rsi              /* A row pointer            */
        movq    %r15, %rdx              /* r pointer                */
        movq    %r13, %r9               /* q pointer                */
        movq    %rbp, %rcx              /* rows left                */

.Lrow:
        vbroadcastsd (%rdx), %ymm2      /* ymm2 = r[i]              */

        /* ---- columns j0 .. j0+7 ---- */
        vmovupd  (%rsi,%r8,8),      %ymm0
        vmovupd  32(%rsi,%r8,8),    %ymm1

        vmulpd   %ymm8,  %ymm0, %ymm13  /* a * p            */
        vmulpd   %ymm9,  %ymm1, %ymm14
        vaddpd   %ymm13, %ymm3,  %ymm3  /* dot partial      */
        vaddpd   %ymm14, %ymm12, %ymm12

        vmulpd   %ymm2,  %ymm0, %ymm15  /* a * r[i]         */
        vmulpd   %ymm2,  %ymm1, %ymm13
        vaddpd   %ymm15, %ymm4,  %ymm4  /* s accumulators   */
        vaddpd   %ymm13, %ymm5,  %ymm5

        /* ---- columns j0+8 .. j0+15 ---- */
        vmovupd  64(%rsi,%r8,8),    %ymm0
        vmovupd  96(%rsi,%r8,8),    %ymm1

        vmulpd   %ymm10, %ymm0, %ymm14
        vmulpd   %ymm11, %ymm1, %ymm15
        vaddpd   %ymm14, %ymm3,  %ymm3
        vaddpd   %ymm15, %ymm12, %ymm12

        vmulpd   %ymm2,  %ymm0, %ymm13
        vmulpd   %ymm2,  %ymm1, %ymm14
        vaddpd   %ymm13, %ymm6,  %ymm6
        vaddpd   %ymm14, %ymm7,  %ymm7

        /* ---- q[i] += partial dot product ---- */
        vaddpd   %ymm12, %ymm3,  %ymm3
        vextractf128 $1, %ymm3, %xmm13
        vaddpd   %xmm13, %xmm3,  %xmm3
        vhaddpd  %xmm3,  %xmm3,  %xmm3
        vaddsd   (%r9),  %xmm3,  %xmm3
        vmovsd   %xmm3,  (%r9)

        addq    %rax, %rsi              /* next row of A            */
        addq    $8, %rdx                /* next r[i]                */
        addq    $8, %r9                 /* next q[i]                */
        decq    %rcx
        jnz     .Lrow

        /* ---- store s[j0..j0+15] ---- */
        vmovupd %ymm4,      (%r12,%r8,8)
        vmovupd %ymm5,  32(%r12,%r8,8)
        vmovupd %ymm6,  64(%r12,%r8,8)
        vmovupd %ymm7,  96(%r12,%r8,8)

        addq    $16, %r8
        decq    %r11
        jnz     .Lblock

        /* ---------------- scalar tail for m % 16 columns -------------- */
.Ltail:
        movq    %rbx, %r8
        andq    $-16, %r8               /* j0 = m & ~15             */
        movq    %rbx, %rcx
        subq    %r8, %rcx               /* leftover columns         */
        jz      .Ldone

        /* zero the tail part of s */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r8, %r11
.Lzs:
        vmovsd  %xmm0, (%r12,%r11,8)
        incq    %r11
        cmpq    %r11, %rbx
        ja      .Lzs

        movq    %rdi, %rsi              /* A row pointer            */
        movq    %r15, %rdx              /* r pointer                */
        movq    %r13, %r9               /* q pointer                */
        movq    %rbp, %r10              /* rows left                */

.Ltrow:
        vmovsd  (%rdx), %xmm2           /* r[i]                     */
        vxorpd  %xmm3, %xmm3, %xmm3     /* dot partial              */
        movq    %r8, %r11
.Ltcol:
        vmovsd  (%rsi,%r11,8), %xmm0    /* a = A[i][j]              */
        vmovsd  (%r14,%r11,8), %xmm1    /* p[j]                     */
        vmulsd  %xmm1, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3     /* dot += a * p[j]          */
        vmulsd  %xmm2, %xmm0, %xmm4
        vaddsd  (%r12,%r11,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r12,%r11,8)    /* s[j] += a * r[i]         */
        incq    %r11
        cmpq    %r11, %rbx
        ja      .Ltcol

        vaddsd  (%r9), %xmm3, %xmm3     /* q[i] += dot              */
        vmovsd  %xmm3, (%r9)

        addq    %rax, %rsi
        addq    $8, %rdx
        addq    $8, %r9
        decq    %r10
        jnz     .Ltrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
