/*  bicg: s = A^T * r ;  q = A * p
 *  A is n x m row-major.  s, q are outputs (uninitialized on entry).
 *
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r)
 *
 *  System V AMD64, GNU as, AT&T syntax.  Uses AVX (256-bit), no AVX-512.
 *
 *  Algorithm:
 *    - s is treated column-wise: s = sum_i r[i] * A_row_i, accumulated row
 *      by row with vector FMA-style mul+add over the full row width.
 *    - q[i] is the dot product of row i of A with p, computed with vector
 *      mul+add, then horizontally reduced.  Both phases share the same
 *      row loop and handle the m % 4 remainder scalars.
 */

    .text
    .p2align 4
    .globl bicg
    .type  bicg, @function
bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* 7th argument (r) is on the stack: rsp+8 at entry, +48 after 6 pushes */
    movq  56(%rsp), %r14            /* r14 = r */

    movq  %rdi, %rbx                /* rbx = m  */
    movq  %rsi, %r15                /* r15 = n  (row counter) */
    movq  %rcx, %rbp                /* rbp = s  (base) */
    movq  %r9,  %r12                /* r12 = p  (base) */
    movq  %rbx, %r13
    shlq  $3, %r13                  /* r13 = m*8 : row stride of A in bytes */

    /* rdx = A (row pointer, advanced by m*8 each iteration)
       r8  = q (element pointer, advanced by 8 each iteration)          */

    /* ---------------- zero s (m doubles) ---------------- */
    vxorpd %ymm0, %ymm0, %ymm0
    movq  %rbp, %rcx
    movq  %rbx, %rsi
.Lzero_blk:
    cmpq  $4, %rsi
    jb    .Lzero_tail
    vmovupd %ymm0, (%rcx)
    addq  $32, %rcx
    subq  $4, %rsi
    jmp   .Lzero_blk
.Lzero_tail:
    testq %rsi, %rsi
    jz    .Lzero_done
.Lzero_tl:
    vmovsd %xmm0, (%rcx)
    addq  $8, %rcx
    decq  %rsi
    jnz   .Lzero_tl
.Lzero_done:

    /* ---------------- main row loop: i = 0 .. n-1 ---------------- */
.Lrow_loop:
    vbroadcastsd (%r14), %ymm1      /* ymm1 = r[i] replicated */
    addq  $8, %r14

    /* ---- Phase A: s[0..m-1] += r[i] * A[i*m + 0..m-1] ---- */
    movq  %rdx, %r9                 /* r9 = row of A */
    movq  %rbp, %rcx                /* rcx = s */
    movq  %rbx, %rsi                /* rsi = m */
.Lacc_blk:
    cmpq  $4, %rsi
    jb    .Lacc_tail
    vmovupd (%r9), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2      /* row chunk * r[i]        */
    vmovupd (%rcx), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3      /* accumulate into s       */
    vmovupd %ymm3, (%rcx)
    addq  $32, %r9
    addq  $32, %rcx
    subq  $4, %rsi
    jmp   .Lacc_blk
.Lacc_tail:
    testq %rsi, %rsi
    jz    .Lacc_done
.Lacc_tl:
    vmovsd (%r9), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rcx), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx)
    addq  $8, %r9
    addq  $8, %rcx
    decq  %rsi
    jnz   .Lacc_tl
.Lacc_done:

    /* ---- Phase B: q[i] = dot( A[i*m .. i*m+m-1], p[0..m-1] ) ---- */
    vxorpd %ymm4, %ymm4, %ymm4      /* vector accumulator = 0 */
    movq  %rdx, %r10                /* r10 = row of A */
    movq  %r12, %r11                /* r11 = p */
    movq  %rbx, %rsi                /* rsi = m */
.Ldot_blk:
    cmpq  $4, %rsi
    jb    .Ldot_tail
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    addq  $32, %r10
    addq  $32, %r11
    subq  $4, %rsi
    jmp   .Ldot_blk
.Ldot_tail:
    testq %rsi, %rsi
    jz    .Ldot_done
.Ldot_tl:
    vmovsd (%r10), %xmm2
    vmulsd (%r11), %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    addq  $8, %r10
    addq  $8, %r11
    decq  %rsi
    jnz   .Ldot_tl
.Ldot_done:
    /* horizontal sum of ymm4 (4 lanes) */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4      /* low  = d0+d2, high = d1+d3 */
    movhlps %xmm4, %xmm5            /* xmm5 = d1+d3             */
    vaddsd %xmm5, %xmm4, %xmm4      /* total                    */
    vmovsd %xmm4, (%r8)
    addq  $8, %r8

    /* advance to next row */
    addq  %r13, %rdx
    decq  %r15
    jnz   .Lrow_loop

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size bicg, .-bicg
