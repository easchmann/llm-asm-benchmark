/*
 *  cg -- conjugate gradient for the 3-D 7 point Laplacian
 *
 *   double cg(long nx, long ny, long nz, long iters,
 *             const double *b, double *x, double *work);
 *
 *   GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *   SSE2/AVX/AVX2 only (no AVX-512, no FMA), no external calls.
 */

        .text

        /* ================================================================
           DOT  PA, PB
              %xmm0 = sum_{i=0}^{n-1} PA[i] * PB[i]        (n lives at 0(%rsp))
           clobbers %rax %rcx %rdx %ymm0..%ymm3 %xmm4
           ================================================================ */
        .macro DOT PA, PB
        movq    0(%rsp), %rdx           /* n */
        xorq    %rcx, %rcx              /* i */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vxorps  %xmm4, %xmm4, %xmm4     /* tail accumulator */
        movq    %rdx, %rax
        shrq    $3, %rax                /* n / 8 */
        testq   %rax, %rax
        jz      .Ldg8\@
.Ldg8l\@:
        vmovupd (\PA,%rcx,8), %ymm2
        vmovupd (\PB,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(\PA,%rcx,8), %ymm2
        vmovupd 32(\PB,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %rcx
        decq    %rax
        jnz     .Ldg8l\@
.Ldg8\@:
        movq    %rdx, %rax
        subq    %rcx, %rax              /* elements left */
        cmpq    $4, %rax
        jb      .Ldgs\@
.Ldg4l\@:
        vmovupd (\PA,%rcx,8), %ymm2
        vmovupd (\PB,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rcx
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Ldg4l\@
.Ldgs\@:
        testq   %rax, %rax
        jz      .Ldgr\@
.Ldgsl\@:
        vmovsd  (\PA,%rcx,8), %xmm2
        vmovsd  (\PB,%rcx,8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        incq    %rcx
        decq    %rax
        jnz     .Ldgsl\@
.Ldgr\@:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        .endm

        /* ================================================================
           APPLY_STENCIL  AM, AN
              AN[c] = 6*AM[c] - (the six existing neighbours)
              over the whole nx*ny*nz grid.
              Needs: r12 = nx, r13 = ny, r14 = nz,
                     32(%rsp) = ny*nz*8, 40(%rsp) = nz*8.
              Scratch slots 48..72(%rsp) are used for the i/j counters.
           ================================================================ */
        .macro APPLY_STENCIL AM, AN
        movq    \AM, %rsi               /* source base */
        movq    \AN, %rdi               /* destination base */
        movq    32(%rsp), %r10          /* SI = ny*nz*8 */
        movq    40(%rsp), %r11          /* SJ = nz*8    */
        movq    $0, 48(%rsp)            /* i position */
        movq    %r12, 56(%rsp)          /* i left (incl. current) */
.Lap_i\@:
        movq    $0, 64(%rsp)            /* j position */
        movq    %r13, 72(%rsp)          /* j left (incl. current) */
.Lap_j\@:
        /* ---- k direction: 6*u[c] - u[c-1] - u[c+1] (k boundaries) ---- */
        cmpq    $1, %r14
        jne     .Lap_kg\@
        vmovsd  (%rsi), %xmm0           /* nz == 1 */
        vmulsd  .LC6s(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        jmp     .Lap_kd\@
.Lap_kg\@:
        vmovsd  (%rsi), %xmm0           /* k = 0 */
        vmulsd  .LC6s(%rip), %xmm0, %xmm0
        vsubsd  8(%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        movq    %r14, %rcx
        decq    %rcx
        vmovsd  (%rsi,%rcx,8), %xmm0    /* k = nz-1 */
        vmulsd  .LC6s(%rip), %xmm0, %xmm0
        vsubsd  -8(%rsi,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        movq    %r14, %rax
        subq    $2, %rax                /* rax = nz-2 = last middle index */
        movq    %rax, %r8
        movq    %rax, %rcx
        shrq    $2, %rcx                /* vector iterations */
        movq    $1, %r9                 /* k = 1 */
        testq   %rcx, %rcx
        jz      .Lap_mt\@
.Lap_mv\@:
        vmovupd (%rsi,%r9,8), %ymm0
        vmovupd -8(%rsi,%r9,8), %ymm1
        vmovupd 8(%rsi,%r9,8), %ymm2
        vmulpd  .LC6v(%rip), %ymm0, %ymm0
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%r9,8)
        addq    $4, %r9
        decq    %rcx
        jnz     .Lap_mv\@
.Lap_mt\@:
        cmpq    %r8, %r9
        jg      .Lap_kd\@
.Lap_ms\@:
        vmovsd  (%rsi,%r9,8), %xmm0
        vmulsd  .LC6s(%rip), %xmm0, %xmm0
        vsubsd  -8(%rsi,%r9,8), %xmm0, %xmm0
        vsubsd  8(%rsi,%r9,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%r9,8)
        incq    %r9
        cmpq    %r8, %r9
        jle     .Lap_ms\@
.Lap_kd\@:

        /* ---- j direction : minus the j-1 row ---- */
        cmpq    $0, 64(%rsp)
        je      .Lap_s1d\@
        movq    %rsi, %rdx
        subq    %r11, %rdx
        xorq    %rcx, %rcx
        movq    %r14, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lap_s1t\@
.Lap_s1v\@:
        vmovupd (%rdi,%rcx,8), %ymm0
        vsubpd  (%rdx,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lap_s1v\@
.Lap_s1t\@:
        cmpq    %r14, %rcx
        jge     .Lap_s1d\@
.Lap_s1s\@:
        vmovsd  (%rdi,%rcx,8), %xmm0
        vsubsd  (%rdx,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    %r14, %rcx
        jl      .Lap_s1s\@
.Lap_s1d\@:

        /* ---- minus the j+1 row ---- */
        cmpq    $1, 72(%rsp)
        jle     .Lap_s2d\@
        movq    %rsi, %rdx
        addq    %r11, %rdx
        xorq    %rcx, %rcx
        movq    %r14, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lap_s2t\@
.Lap_s2v\@:
        vmovupd (%rdi,%rcx,8), %ymm0
        vsubpd  (%rdx,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lap_s2v\@
.Lap_s2t\@:
        cmpq    %r14, %rcx
        jge     .Lap_s2d\@
.Lap_s2s\@:
        vmovsd  (%rdi,%rcx,8), %xmm0
        vsubsd  (%rdx,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    %r14, %rcx
        jl      .Lap_s2s\@
.Lap_s2d\@:

        /* ---- minus the i-1 row ---- */
        cmpq    $0, 48(%rsp)
        je      .Lap_s3d\@
        movq    %rsi, %rdx
        subq    %r10, %rdx
        xorq    %rcx, %rcx
        movq    %r14, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lap_s3t\@
.Lap_s3v\@:
        vmovupd (%rdi,%rcx,8), %ymm0
        vsubpd  (%rdx,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lap_s3v\@
.Lap_s3t\@:
        cmpq    %r14, %rcx
        jge     .Lap_s3d\@
.Lap_s3s\@:
        vmovsd  (%rdi,%rcx,8), %xmm0
        vsubsd  (%rdx,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    %r14, %rcx
        jl      .Lap_s3s\@
.Lap_s3d\@:

        /* ---- minus the i+1 row ---- */
        cmpq    $1, 56(%rsp)
        jle     .Lap_s4d\@
        movq    %rsi, %rdx
        addq    %r10, %rdx
        xorq    %rcx, %rcx
        movq    %r14, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lap_s4t\@
.Lap_s4v\@:
        vmovupd (%rdi,%rcx,8), %ymm0
        vsubpd  (%rdx,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lap_s4v\@
.Lap_s4t\@:
        cmpq    %r14, %rcx
        jge     .Lap_s4d\@
.Lap_s4s\@:
        vmovsd  (%rdi,%rcx,8), %xmm0
        vsubsd  (%rdx,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    %r14, %rcx
        jl      .Lap_s4s\@
.Lap_s4d\@:

        /* next row */
        addq    %r11, %rsi
        addq    %r11, %rdi
        incq    64(%rsp)                /* j position */
        decq    72(%rsp)                /* j left */
        jnz     .Lap_j\@
        incq    48(%rsp)                /* i position */
        decq    56(%rsp)                /* i left */
        jnz     .Lap_i\@
        .endm

        /* ================================================================
           double cg(long nx, long ny, long nz, long iters,
                     const double *b, double *x, double *work)
           ================================================================ */
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %rax          /* 7th argument: work */
        subq    $128, %rsp

        movq    %rdi, %r12              /* nx */
        movq    %rsi, %r13              /* ny */
        movq    %rdx, %r14              /* nz */
        movq    %rcx, %r15              /* iters */
        movq    %r8,  %rbx              /* b   */
        movq    %r9,  %rbp              /* x   */
        movq    %rax, 8(%rsp)           /* r = work */

        /* n = nx*ny*nz */
        movq    %r12, %rax
        imulq   %r13, %rax
        imulq   %r14, %rax
        movq    %rax, 0(%rsp)           /* n */

        /* p = work + n, q = work + 2n */
        movq    8(%rsp), %rdx
        leaq    (%rdx,%rax,8), %rcx
        movq    %rcx, 16(%rsp)          /* p */
        leaq    (%rcx,%rax,8), %rdx
        movq    %rdx, 24(%rsp)          /* q */

        /* strides */
        movq    %r13, %rax
        imulq   %r14, %rax              /* ny*nz */
        shlq    $3, %rax
        movq    %rax, 32(%rsp)          /* SI = ny*nz*8 */
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %rax, 40(%rsp)          /* SJ = nz*8    */

        /* apply(x, q) */
        APPLY_STENCIL   %rbp, 24(%rsp)

        /* r[i] = b[i] - q[i]; p[i] = r[i] */
        movq    0(%rsp), %rdx           /* n */
        movq    24(%rsp), %r8           /* q */
        movq    8(%rsp),  %r9           /* r */
        movq    16(%rsp), %r10          /* p */
        xorq    %rcx, %rcx
        movq    %rdx, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lcg_i11\@
.Lcg_i10\@:
        vmovupd (%rbx,%rcx,8), %ymm0
        vsubpd  (%r8,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rcx,8)
        vmovupd %ymm0, (%r10,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lcg_i10\@
.Lcg_i11\@:
        cmpq    %rdx, %rcx
        jge     .Lcg_i13\@
        vmovsd  (%rbx,%rcx,8), %xmm0
        vsubsd  (%r8,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rcx,8)
        vmovsd  %xmm0, (%r10,%rcx,8)
        incq    %rcx
        jmp     .Lcg_i11\@
.Lcg_i13\@:

        /* rr = dot(n, r, r) */
        movq    8(%rsp), %r8
        movq    8(%rsp), %r9
        DOT     %r8, %r9
        vmovsd  %xmm0, 88(%rsp)

        testq   %r15, %r15
        jz      .Lcg_done

.Lcg_iter:
        /* apply(p, q) */
        movq    16(%rsp), %r8
        movq    24(%rsp), %r9
        APPLY_STENCIL   %r8, %r9

        /* alpha = rr / dot(n, p, q) */
        movq    16(%rsp), %r8
        movq    24(%rsp), %r9
        DOT     %r8, %r9                /* %xmm0 = dot(p,q) */
        vmovsd  88(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm2     /* alpha = rr / dot */
        vmovsd  %xmm2, 96(%rsp)

        /* x[i] += alpha*p[i];  r[i] -= alpha*q[i] */
        vbroadcastsd 96(%rsp), %ymm4
        movq    0(%rsp), %rdx
        movq    8(%rsp),  %r8
        movq    16(%rsp), %r9
        movq    24(%rsp), %r10
        xorq    %rcx, %rcx
        movq    %rdx, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lcg_u22\@
.Lcg_u21\@:
        vmovupd (%r9,%rcx,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%rbp,%rcx,8), %ymm0, %ymm1
        vmovupd %ymm1, (%rbp,%rcx,8)
        vmovupd (%r10,%rcx,8), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vmovupd (%r8,%rcx,8), %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lcg_u21\@
.Lcg_u22\@:
        cmpq    %rdx, %rcx
        jge     .Lcg_u24\@
        vmovsd  (%r9,%rcx,8), %xmm0
        vmulsd  96(%rsp), %xmm0, %xmm0
        vaddsd  (%rbp,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp,%rcx,8)
        vmovsd  (%r10,%rcx,8), %xmm1
        vmulsd  96(%rsp), %xmm1, %xmm1
        vmovsd  (%r8,%rcx,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Lcg_u22\@
.Lcg_u24\@:

        /* rr_new = dot(n, r, r); beta = rr_new / rr; rr = rr_new */
        movq    8(%rsp), %r8
        DOT     %r8, %r8
        vmovsd  88(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2     /* beta */
        vmovsd  %xmm2, 104(%rsp)
        vmovsd  %xmm0, 88(%rsp)

        /* p[i] = r[i] + beta*p[i] */
        vbroadcastsd 104(%rsp), %ymm4
        movq    0(%rsp), %rdx
        movq    8(%rsp), %r8
        movq    16(%rsp), %r9
        xorq    %rcx, %rcx
        movq    %rdx, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lcg_p26\@
.Lcg_p25\@:
        vmovupd (%r9,%rcx,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%r8,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rcx,8)
        addq    $4, %rcx
        decq    %rax
        jnz     .Lcg_p25\@
.Lcg_p26\@:
        cmpq    %rdx, %rcx
        jge     .Lcg_p28\@
        vmovsd  (%r9,%rcx,8), %xmm0
        vmulsd  104(%rsp), %xmm0, %xmm0
        vaddsd  (%r8,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rcx,8)
        incq    %rcx
        jmp     .Lcg_p26\@
.Lcg_p28\@:

        decq    %r15
        jnz     .Lcg_iter

.Lcg_done:
        vzeroupper
        vmovsd  88(%rsp), %xmm0         /* return rr */
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section        .rodata
        .align  32
.LC6v:
        .double 6.0, 6.0, 6.0, 6.0
.LC6s:
        .double 6.0
