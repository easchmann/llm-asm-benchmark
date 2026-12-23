/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 *   A, B are n x n x n arrays of doubles, element (i,j,k) is at
 *   index (i*n + j)*n + k, i.e. k is the innermost (stride 1) index.
 *
 *   One time step:
 *     B = A + 0.125 * (D2_i A + D2_j A + D2_k A)   for 1 <= i,j,k <= n-2
 *     A = B + 0.125 * (D2_i B + D2_j B + D2_k B)   for 1 <= i,j,k <= n-2
 *   Boundary elements are never written.
 *
 * Implementation notes
 *   * The innermost loop sweeps over k (contiguous), 4 doubles per AVX2
 *     iteration, scalar cleanup of the last 0..3 elements.
 *   * The destination address is always "source address + bias" where
 *     bias = B - A (or A - B), so no separate destination pointers are
 *     needed inside the loops.
 *   * zmm/ymm indexing neighbours along the j axis costs +-8n bytes and
 *     along the i axis +-8n^2 bytes; both are precomputed as registers,
 *     negated pairs included (LEA cannot subtract).
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        /* sysv: rdi = tsteps, rsi = n, rdx = A, rcx = B */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* [rsp] = j counter */

        testq   %rdi, %rdi
        jle     .Lret
        cmpl    $3, %esi
        jl      .Lret

        /* ---- strides (in bytes) ---- */
        movq    %rsi, %r8
        salq    $3, %r8                 /* r8  = +8n     (k->j increment) */
        movq    %r8, %r9
        negq    %r9                     /* r9  = -8n */
        movq    %rsi, %r10
        imulq   %rsi, %r10              /* n*n */
        salq    $3, %r10                /* r10 = +8n^2   (j->i increment) */
        movq    %r10, %r11
        negq    %r11                    /* r11 = -8n^2 */

        /* ---- dst - src bias, current source base ---- */
        movq    %rcx, %r12
        subq    %rdx, %r12              /* r12 = B - A */
        movq    %rdx, %r13              /* r13 = A      */

        /* ymm7 = (0.125, 0.125, 0.125, 0.125) */
        vmovupd .Lc0125(%rip), %ymm7

.Ltstep:
        movl    $2, %eax                /* two sweeps per time step */

.Lsweep:
        /* r13 = &src[0][0][0] of the current sweep */
        leaq    (%r13,%r10), %r14       /* r14 = &src[1][0][0] */
        leal    -2(%rsi), %edx          /* i counter = n-2 */

.Lil:
        leaq    (%r14,%r8), %r15        /* r15 = &src[i][1][0] */
        addq    %r10, %r14              /* r14 = &src[i+1][0][0] (next plane) */
        leal    -2(%rsi), %ecx          /* j counter = n-2 */
        movl    %ecx, (%rsp)

.Ljl:
        leaq    8(%r15), %rbx           /* rbx = &src[i][j][1] */
        addq    %r8, %r15               /* r15 -> &src[i][j+1][0] */

        /* ---------------- vector part over k ---------------- */
        leal    -2(%rsi), %ecx          /* n-2 interior k values */
        shrl    $2, %ecx                /* / 4 -> vector iterations */
        testl   %ecx, %ecx
        je      .Ltail

.Lvl:
        vmovupd     (%rbx), %ymm0       /* A[i][j][k]   */
        vmovupd   -8(%rbx), %ymm1       /* A[i][j][k-1] */
        vmovupd    8(%rbx), %ymm2       /* A[i][j][k+1] */
        leaq    (%rbx,%r9), %rbp
        vmovupd   (%rbp), %ymm3         /* A[i][j-1][k] */
        leaq    (%rbx,%r8), %rbp
        vmovupd   (%rbp), %ymm4         /* A[i][j+1][k] */
        leaq    (%rbx,%r11), %rbp
        vmovupd   (%rbp), %ymm5         /* A[i-1][j][k] */
        leaq    (%rbx,%r10), %rbp
        vmovupd   (%rbp), %ymm6         /* A[i+1][j][k] */

        vaddpd      %ymm2, %ymm1, %ymm1 /* (k-1)+(k+1) */
        vaddpd      %ymm4, %ymm3, %ymm3 /* (j-1)+(j+1) */
        vaddpd      %ymm6, %ymm5, %ymm5 /* (i-1)+(i+1) */
        vaddpd      %ymm3, %ymm1, %ymm1
        vaddpd      %ymm5, %ymm1, %ymm1 /* sum of 6 neighbours */
        vaddpd      %ymm0, %ymm0, %ymm0 /* 2A */
        vaddpd      %ymm0, %ymm1, %ymm1 /* sum + 2A */
        vmulpd      %ymm7, %ymm1, %ymm1 /* * 0.125 */
        vmovupd     %ymm1, (%rbx,%r12)  /* dest = src + bias */

        addq    $32, %rbx
        decl    %ecx
        jne     .Lvl

        /* ---------------- scalar tail (0..3 points) ---------------- */
.Ltail:
        leal    -2(%rsi), %ebp
        andl    $3, %ebp
        testl   %ebp, %ebp
        je      .Lrowdone

.Lsl:
        vmovsd      (%rbx), %xmm0       /* A[i][j][k] */
        vmovsd    -8(%rbx), %xmm1       /* A[i][j][k-1] */
        vaddsd      8(%rbx), %xmm1, %xmm1
        leaq    (%rbx,%r9), %rcx
        vaddsd      (%rcx), %xmm1, %xmm1
        leaq    (%rbx,%r8), %rcx
        vaddsd      (%rcx), %xmm1, %xmm1
        leaq    (%rbx,%r11), %rcx
        vaddsd      (%rcx), %xmm1, %xmm1
        leaq    (%rbx,%r10), %rcx
        vaddsd      (%rcx), %xmm1, %xmm1
        vaddsd      %xmm0, %xmm0, %xmm0 /* 2A */
        vaddsd      %xmm0, %xmm1, %xmm1 /* sum + 2A */
        vmulsd      %xmm7, %xmm1, %xmm1 /* * 0.125 */
        vmovsd      %xmm1, (%rbx,%r12)

        addq    $8, %rbx
        decl    %ebp
        jne     .Lsl

.Lrowdone:
        decl    (%rsp)                  /* next j */
        jne     .Ljl

        decl    %edx                    /* next i */
        jne     .Lil

        /* ---- switch to the other array: src = A + bias, bias = -bias ---- */
        addq    %r12, %r13
        negq    %r12

        decl    %eax                    /* second half of the step */
        jne     .Lsweep

        decq    %rdi
        jne     .Ltstep

.Lret:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.Lc0125:
        .double 0.125, 0.125, 0.125, 0.125
