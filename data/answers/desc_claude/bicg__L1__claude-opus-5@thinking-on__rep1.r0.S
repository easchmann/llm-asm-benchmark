/* bicg: BiCG kernel (call-id: 960712)
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 *   s[0..m-1] = 0
 *   for i in 0..n-1:
 *       q[i] = sum_j A[i*m+j] * p[j]
 *       for j in 0..m-1: s[j] += r[i] * A[i*m+j]
 *
 * x86-64 System V, AVX/AVX2 (no AVX-512, no FMA).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r */
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        /* r11 = m & ~7, r13 = m & ~3  (loop trip bounds) */
        movq    %rdi, %r11
        andq    $-8, %r11
        movq    %rdi, %r13
        andq    $-4, %r13

        vxorpd  %xmm0, %xmm0, %xmm0

        /* ---------------- zero s[0..m-1] ---------------- */
        xorq    %rax, %rax
        testq   %rdi, %rdi
        jle     .Lzero_done
.Lzero_vec:
        cmpq    %r13, %rax
        jge     .Lzero_tail
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rdi, %rax
        jge     .Lzero_done
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_tail
.Lzero_done:

        testq   %rsi, %rsi
        jle     .Ldone

        /* ---------------- row loop ---------------- */
        movq    %rdx, %r12              /* r12 = &A[i*m] */
        xorq    %rbx, %rbx              /* rbx = i */

.Lrow:
        vbroadcastsd (%r10,%rbx,8), %ymm3   /* ymm3 = r[i] (broadcast) */
        vxorpd  %xmm0, %xmm0, %xmm0        /* dot accumulator 0 */
        vxorpd  %xmm1, %xmm1, %xmm1        /* dot accumulator 1 */
        xorq    %rax, %rax                 /* rax = j */

        /* -------- 8 doubles per iteration -------- */
.Lj8:
        cmpq    %r11, %rax
        jge     .Lj8_end

        vmovupd (%r12,%rax,8), %ymm2
        vmovupd 32(%r12,%rax,8), %ymm6

        vmulpd  (%r9,%rax,8), %ymm2, %ymm4      /* A*p */
        vmulpd  32(%r9,%rax,8), %ymm6, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1

        vmulpd  %ymm3, %ymm2, %ymm2             /* r[i]*A */
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  32(%rcx,%rax,8), %ymm6, %ymm6
        vmovupd %ymm2, (%rcx,%rax,8)
        vmovupd %ymm6, 32(%rcx,%rax,8)

        addq    $8, %rax
        jmp     .Lj8
.Lj8_end:
        vaddpd  %ymm1, %ymm0, %ymm0

        /* -------- one optional 4-wide step -------- */
        cmpq    %r13, %rax
        jge     .Lhsum

        vmovupd (%r12,%rax,8), %ymm2
        vmulpd  (%r9,%rax,8), %ymm2, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%rax,8)
        addq    $4, %rax

        /* -------- horizontal sum of ymm0 -------- */
.Lhsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* -------- scalar remainder -------- */
.Ljs:
        cmpq    %rdi, %rax
        jge     .Lrow_end
        vmovsd  (%r12,%rax,8), %xmm2
        vmulsd  (%r9,%rax,8), %xmm2, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%rax,8)
        incq    %rax
        jmp     .Ljs

.Lrow_end:
        vmovsd  %xmm0, (%r8,%rbx,8)     /* q[i] */
        leaq    (%r12,%rdi,8), %r12     /* next row */
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
