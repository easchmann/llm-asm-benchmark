/* bicg: s = A^T * r, q = A * p   (A is n x m, row-major)
 *
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *
 * SysV AMD64:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * Strategy:
 *   - zero s (vectorized)
 *   - walk the rows of A two at a time, keeping the per-element update
 *     order  s[j] = (s[j] + r[i]*A[i][j]) + r[i+1]*A[i+1][j]
 *     identical to the scalar reference, while halving the traffic on s.
 *   - q[i] is a 4-wide vector dot-product reduction (+ scalar tail).
 *   - only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r11           /* r (7th argument, on stack) */
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        /* ---------------- s[0..m-1] = 0.0 ---------------- */
        vxorpd  %xmm0, %xmm0, %xmm0     /* also zeroes upper half of ymm0 */
        xorq    %rax, %rax
        leaq    -3(%rdi), %rbx          /* m-3 */
        .p2align 4
.Lz4:
        cmpq    %rbx, %rax
        jge     .Lz1
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
        .p2align 4
.Lz1:
        cmpq    %rdi, %rax
        jge     .Lzdone
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lz1
.Lzdone:

        leaq    -3(%rdi), %r13          /* vector limit: j < m-3 */
        movq    %rsi, %r12              /* rows remaining */
        movq    %rdi, %r10
        shlq    $3, %r10                /* row stride in bytes = m*8 */

        cmpq    $2, %r12
        jl      .Lsingle

/* ================= two rows at a time ================= */
        .p2align 4
.Lpair:
        vbroadcastsd (%r11), %ymm14     /* r[i]   */
        vbroadcastsd 8(%r11), %ymm15    /* r[i+1] */
        vxorpd  %ymm12, %ymm12, %ymm12  /* q[i]   accumulator */
        vxorpd  %ymm13, %ymm13, %ymm13  /* q[i+1] accumulator */
        leaq    (%rdx,%r10), %rbx       /* pointer to row i+1 */
        xorq    %rax, %rax

        .p2align 4
.Lp4:
        cmpq    %r13, %rax
        jge     .Lp4end
        vmovupd (%rdx,%rax,8), %ymm0    /* A[i][j..j+3]   */
        vmovupd (%rbx,%rax,8), %ymm1    /* A[i+1][j..j+3] */
        vmovupd (%rcx,%rax,8), %ymm2    /* s[j..j+3]      */
        vmulpd  %ymm14, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm1, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%rax,8)
        vmovupd (%r9,%rax,8), %ymm5     /* p[j..j+3] */
        vmulpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm12, %ymm12
        vaddpd  %ymm1, %ymm13, %ymm13
        addq    $4, %rax
        jmp     .Lp4
        .p2align 4
.Lp4end:
        /* horizontal reductions of the two accumulators */
        vextractf128 $1, %ymm12, %xmm0
        vaddpd  %xmm0, %xmm12, %xmm12
        vhaddpd %xmm12, %xmm12, %xmm12
        vextractf128 $1, %ymm13, %xmm1
        vaddpd  %xmm1, %xmm13, %xmm13
        vhaddpd %xmm13, %xmm13, %xmm13

        .p2align 4
.Lp1:
        cmpq    %rdi, %rax
        jge     .Lp1end
        vmovsd  (%rdx,%rax,8), %xmm0
        vmovsd  (%rbx,%rax,8), %xmm1
        vmovsd  (%rcx,%rax,8), %xmm2
        vmulsd  %xmm14, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm1, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%rax,8)
        vmovsd  (%r9,%rax,8), %xmm5
        vmulsd  %xmm5, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm12, %xmm12
        vaddsd  %xmm1, %xmm13, %xmm13
        addq    $1, %rax
        jmp     .Lp1
.Lp1end:
        vmovsd  %xmm12, (%r8)
        vmovsd  %xmm13, 8(%r8)
        addq    $16, %r8
        addq    $16, %r11
        leaq    (%rbx,%r10), %rdx       /* advance A by two rows */
        subq    $2, %r12
        cmpq    $2, %r12
        jge     .Lpair

/* ================= possible last single row ================= */
.Lsingle:
        testq   %r12, %r12
        jle     .Ldone
        vbroadcastsd (%r11), %ymm14
        vxorpd  %ymm12, %ymm12, %ymm12
        xorq    %rax, %rax
        .p2align 4
.Ls4:
        cmpq    %r13, %rax
        jge     .Ls4end
        vmovupd (%rdx,%rax,8), %ymm0
        vmovupd (%rcx,%rax,8), %ymm2
        vmulpd  %ymm14, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%rax,8)
        vmulpd  (%r9,%rax,8), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm12, %ymm12
        addq    $4, %rax
        jmp     .Ls4
.Ls4end:
        vextractf128 $1, %ymm12, %xmm0
        vaddpd  %xmm0, %xmm12, %xmm12
        vhaddpd %xmm12, %xmm12, %xmm12
        .p2align 4
.Ls1:
        cmpq    %rdi, %rax
        jge     .Ls1end
        vmovsd  (%rdx,%rax,8), %xmm0
        vmovsd  (%rcx,%rax,8), %xmm2
        vmulsd  %xmm14, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%rax,8)
        vmulsd  (%r9,%rax,8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm12, %xmm12
        addq    $1, %rax
        jmp     .Ls1
.Ls1end:
        vmovsd  %xmm12, (%r8)

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
