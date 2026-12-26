/* bicg: s = A^T * r ; q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 args:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 *
 * A is n x m, row-major: A[i][j] at A + 8*(i*m + j).
 * One pass over A: each 4-double chunk is loaded once and used for both
 * products. Plain AVX (no FMA, no AVX-512), unaligned accesses throughout.
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    /* Fetch the 7th argument (r) from the stack before pushing anything. */
    movq    8(%rsp), %r10           /* r10 = r base */

    pushq   %rbx
    pushq   %r12
    pushq   %r13

    leaq    0(,%rdi,8), %r11        /* r11 = row stride = 8*m bytes */
    movq    %rdi, %r12
    andq    $-4, %r12               /* r12 = m & -4 : vector element bound */

    /* ---------------- Phase 0: s[0..m-1] = 0 ---------------- */
    vxorpd  %ymm4, %ymm4, %ymm4     /* zero register */
    xorl    %r13d, %r13d            /* j = 0 */
.Lzs_vec:
    cmpq    %r12, %r13
    jge     .Lzs_rem
    vmovupd %ymm4, (%rcx,%r13,8)    /* s[j..j+3] = 0 */
    addq    $4, %r13
    jmp     .Lzs_vec
.Lzs_rem:
    cmpq    %rdi, %r13
    jge     .Lzs_done
    vmovsd  %xmm4, (%rcx,%r13,8)    /* s[j] = 0 */
    incq    %r13
    jmp     .Lzs_rem
.Lzs_done:

    /* ---------------- Outer loop: for i = 0..n-1 ---------------- */
    xorl    %ebx, %ebx              /* rbx = i */
.Lrow:
    cmpq    %rsi, %rbx
    jge     .Ldone

    vbroadcastsd (%r10,%rbx,8), %ymm3   /* ymm3 = {r[i],r[i],r[i],r[i]} */
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0 = q[i] partial sums */
    xorl    %r13d, %r13d                /* j = 0 */

    /* ---------------- Inner vector loop: j in steps of 4 ---------------- */
.Lvec:
    cmpq    %r12, %r13
    jge     .Lhsum
    vmovupd (%rdx,%r13,8), %ymm1        /* A[i][j..j+3] */
    vmulpd  (%r9,%r13,8), %ymm1, %ymm2  /* A * p[j..j+3] */
    vaddpd  %ymm2, %ymm0, %ymm0         /* q accumulator */
    vmulpd  %ymm3, %ymm1, %ymm1         /* A * r[i] */
    vaddpd  (%rcx,%r13,8), %ymm1, %ymm1 /* += s[j..j+3] */
    vmovupd %ymm1, (%rcx,%r13,8)        /* store s */
    addq    $4, %r13
    jmp     .Lvec

    /* --------- Horizontal sum of ymm0 -> low 64 bits of xmm0 --------- */
.Lhsum:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* ------------- Scalar remainder: j from m & -4 to m-1 ------------- */
.Lrem:
    cmpq    %rdi, %r13
    jge     .Lstore
    vmovsd  (%rdx,%r13,8), %xmm1        /* A[i][j] */
    vmulsd  (%r9,%r13,8), %xmm1, %xmm2  /* A * p[j] */
    vaddsd  %xmm2, %xmm0, %xmm0         /* q accumulator (low lane) */
    vmulsd  %xmm3, %xmm1, %xmm1         /* A * r[i] (low lane of broadcast) */
    vaddsd  (%rcx,%r13,8), %xmm1, %xmm1 /* += s[j] */
    vmovsd  %xmm1, (%rcx,%r13,8)        /* store s */
    incq    %r13
    jmp     .Lrem

.Lstore:
    vmovsd  %xmm0, (%r8,%rbx,8)         /* q[i] = result */
    addq    %r11, %rdx                  /* advance A by one row (8*m bytes) */
    incq    %rbx
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
