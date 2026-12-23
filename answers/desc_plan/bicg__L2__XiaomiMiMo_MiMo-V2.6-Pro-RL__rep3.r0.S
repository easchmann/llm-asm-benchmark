/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A is n x m, row-major: A[i*m + j].  s = A^T r (m elems), q = A p (n elems).
 *
 * One streaming pass over A with the inner loop running over columns:
 *   q[i] : per-row dot product accumulated in registers,
 *   s[j] : broadcast r[i], read-modify-write of s[j] for every column.
 *
 * Register usage (after the prologue):
 *   rbx  = m                 r12 = rows left (n)
 *   r13  = s base            r14 = p base
 *   r15  = m >> 4            rdi = (m>>2)&3      rsi = m & 3
 *   rdx  = running pointer into A (row stride is implicit: exactly m
 *                                                                   elements per row)
 *   rcx  = running pointer into s   (re-based to r13 each row)
 *   r9   = running pointer into p   (re-based to r14 each row)
 *   r8   = running pointer into q   r11 = running pointer into r
 *   r10, rax = scratch counters / pointers
 *
 *   ymm0-ymm3   A group temporaries          ymm11-ymm14  p group temporaries
 *   ymm15       scratch for the s update
 *   ymm4-ymm7   q accumulators (16-wide block)
 *   ymm8        q accumulator (4-wide leftovers)
 *   ymm9        broadcast of r[i]
 *   ymm10/xmm10 scalar q accumulator for the element tail
 *
 * NOTE: the plan listed xmm5 as the scalar tail accumulator while ymm5 is
 * one of the four vector accumulators; that is a register conflict, fixed
 * here by using ymm10/xmm10 for the scalar tail accumulator.
 *
 * Every array access is unaligned (VMOVUPD/VMOVSD); nothing is called.
 */
        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        /* 7th argument (r) lives at [rsp + 8]; grab it before any push. */
        movq    8(%rsp), %r11

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  r11=r */
        movq    %rdi, %rbx              /* rbx = m (kept for the whole call) */
        movq    %rsi, %r12              /* r12 = n, rows remaining           */
        movq    %rcx, %r13              /* r13 = s base                      */
        movq    %r9,  %r14              /* r14 = p base                      */

        movq    %rdi, %r15
        shrq    $4, %r15                /* r15 = m >> 4                      */

        movq    %rdi, %rsi
        andl    $3, %esi                /* rsi = m & 3                       */

        movq    %rdi, %r10
        shrq    $2, %r10
        andl    $3, %r10d
        movq    %r10, %rdi              /* rdi = (m >> 2) & 3                */
                                        /* 16*(m>>4) + 4*((m>>2)&3) + (m&3) = m */

        /* ---------------------------------------------------------------- *
         * Zero s (m elements): (m>>2) vector stores of four zeros and then
         * (m&3) scalar stores.  rcx is scratch here (it is reloaded from r13
         * at the start of every row).
         * ---------------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbx, %r10
        shrq    $2, %r10                /* count = m >> 2                    */
        movq    %r13, %rax              /* destination pointer               */
        testq   %r10, %r10
        je      .Lzero_scalar
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %r10
        jne     .Lzero_vec
.Lzero_scalar:
        movq    %rbx, %rcx
        andl    $3, %ecx                /* count = m & 3                     */
        testq   %rcx, %rcx
        je      .Lzero_done
.Lzero_s_loop:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jne     .Lzero_s_loop
.Lzero_done:

        testq   %r12, %r12
        je      .Lreturn

        /* ---------------------------------------------------------------- *
         * Outer loop: one iteration per row i = 0 .. n-1
         * ---------------------------------------------------------------- */
        .p2align 4
.Lrow:
        movq    %r13, %rcx              /* s pointer restarted at column 0   */
        movq    %r14, %r9               /* p pointer restarted at column 0   */
        vxorpd  %ymm4, %ymm4, %ymm4     /* q accumulators                    */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm10,%ymm10,%ymm10    /* scalar tail accumulator           */
        vbroadcastsd (%r11), %ymm9      /* ymm9 = r[i]                       */

        /* ---- inner block A: m >> 4 iterations of 16 doubles (128 B) ----- */
        movq    %r15, %r10
        testq   %r10, %r10
        je      .Lmid
        .p2align 4
.Lbig:
        vmovupd 0(%rdx), %ymm0          /* A[i, j .. j+15]                    */
        vmovupd 32(%rdx), %ymm1
        vmovupd 64(%rdx), %ymm2
        vmovupd 96(%rdx), %ymm3
        vmovupd 0(%r9), %ymm11          /* p[j .. j+15]                       */
        vmovupd 32(%r9), %ymm12
        vmovupd 64(%r9), %ymm13
        vmovupd 96(%r9), %ymm14

        vmulpd  %ymm11, %ymm0, %ymm11   /* A * p                             */
        vmulpd  %ymm12, %ymm1, %ymm12
        vmulpd  %ymm13, %ymm2, %ymm13
        vmulpd  %ymm14, %ymm3, %ymm14
        vaddpd  %ymm11, %ymm4, %ymm4    /* accumulate into q dot product     */
        vaddpd  %ymm12, %ymm5, %ymm5
        vaddpd  %ymm13, %ymm6, %ymm6
        vaddpd  %ymm14, %ymm7, %ymm7

        vmovupd 0(%rcx), %ymm15         /* s[j .. j+15]                      */
        vmulpd  %ymm9, %ymm0, %ymm0     /* A * r[i]                          */
        vaddpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rcx)

        vmovupd 32(%rcx), %ymm15
        vmulpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx)

        vmovupd 64(%rcx), %ymm15
        vmulpd  %ymm9, %ymm2, %ymm2
        vaddpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm2, 64(%rcx)

        vmovupd 96(%rcx), %ymm15
        vmulpd  %ymm9, %ymm3, %ymm3
        vaddpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm3, 96(%rcx)

        addq    $128, %rdx              /* exactly 16 columns consumed       */
        addq    $128, %rcx
        addq    $128, %r9
        decq    %r10
        jne     .Lbig

        /* ---- inner block B: (m>>2)&3 iterations of 4 doubles ----------- */
.Lmid:
        movq    %rdi, %r10
        testq   %r10, %r10
        je      .Ltail
.Lmid_loop:
        vmovupd (%rdx), %ymm0           /* A[i, j .. j+3]                    */
        vmovupd (%r9), %ymm11           /* p[j .. j+3]                       */
        vmulpd  %ymm11, %ymm0, %ymm11
        vaddpd  %ymm11, %ymm8, %ymm8

        vmovupd (%rcx), %ymm15          /* s[j .. j+3]                       */
        vmulpd  %ymm9, %ymm0, %ymm0
        vaddpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)

        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %r9
        decq    %r10
        jne     .Lmid_loop

        /* ---- inner block C: m & 3 scalar elements ---------------------- */
.Ltail:
        movq    %rsi, %r10
        testq   %r10, %r10
        je      .Lreduce
.Ltail_loop:
        vmovsd  (%rdx), %xmm0           /* a = A[i, j]                       */
        vmovsd  (%r9),  %xmm1           /* p[j]                              */
        vmulsd  %xmm1, %xmm0, %xmm1     /* a * p[j]                          */
        vaddsd  %xmm1, %xmm10, %xmm10   /* scalar q accumulator              */

        vmulsd  %xmm9, %xmm0, %xmm0     /* a * r[i]                          */
        vmovsd  (%rcx), %xmm1           /* s[j]                              */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rdx
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r10
        jne     .Ltail_loop

        /* ---- reduce the q dot product and store q[i] ------------------- */
.Lreduce:
        vaddpd  %ymm8, %ymm4, %ymm4     /* merge all accumulators            */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm1   /* upper 128 bits                    */
        vaddpd  %xmm1, %xmm4, %xmm4     /* (d0+d2, d1+d3)                    */
        vpermilpd $1, %xmm4, %xmm1      /* swap the two doubles              */
        vaddsd  %xmm1, %xmm4, %xmm4     /* full vector sum                   */
        vaddsd  %xmm10, %xmm4, %xmm4    /* plus the scalar tail              */
        vmovsd  %xmm4, (%r8)            /* q[i]                              */

        addq    $8, %r8
        addq    $8, %r11
        decq    %r12
        jne     .Lrow

.Lreturn:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section        .note.GNU-stack,"",@progbits
