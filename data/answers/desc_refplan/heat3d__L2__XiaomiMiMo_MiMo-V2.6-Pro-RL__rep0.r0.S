/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * tsteps steps of an explicit 3-D heat stencil.  One step is
 *
 *   B[i][j][k] = A[i][j][k]
 *        + 0.125 * ( A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
 *                  + A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]
 *                  + A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1] )
 *
 * followed by the same update from B into A.  Only interior points
 * 1 <= i, j, k <= n-2 are written; the boundaries of both arrays are
 * never touched.  Element (i,j,k) lives at 8*((i*n + j)*n + k) bytes.
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * The work is split into 2*tsteps half-steps.  In a half-step rdx is
 * the source array and rcx the destination array; the two are swapped
 * after every half-step (A -> B, then B -> A, ...).
 *
 * Register map inside the half-step loops:
 *   rdi  = remaining half-steps        rsi = n
 *   rdx  = source array base           rcx = destination array base
 *   rax  = &src[i][j][0]               r14 = &dst[i][j][0]
 *   rbx  = &src[i-1][j][0]             rbp = &src[i+1][j][0]
 *   r12  = &src[i][j-1][0]             r13 = &src[i][j+1][0]
 *   r8   = remaining i iterations      r9  = remaining j iterations
 *   r10  = k                           r11 = vector end / scalar bound
 *   ymm15 = 0.125 broadcast
 *
 * The six line pointers are advanced incrementally: every j-iteration
 * adds 8*n to each of them (lea with rsi scaled by 8), and because the
 * j-loop leaves them on the row j = n-1 while the next i-row starts at
 * j = 1, the i-advance adds exactly 16*n to each of them.  Hence no
 * register has to hold 8*n or 8*n*n while the k-loops run.  r11 is
 * reused: first it holds the end of the vector part, then the exclusive
 * bound of the scalar tail.
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        addq    %rdi, %rdi                  /* rdi = 2 * tsteps half-steps */
        jle     .Ldone                      /* nothing to do if tsteps <= 0 */
        vbroadcastsd .LC0(%rip), %ymm15     /* ymm15 = { 0.125 | ... | 0.125 } */

/* --- one half-step: source = rdx, destination = rcx ---------------- */
.Lhalf:
        /* line pointers for (i, j) = (1, 1) */
        leaq    (,%rsi,8), %r10             /* r10 = 8*n            */
        movq    %r10, %r11
        imulq   %rsi, %r11                  /* r11 = 8*n*n          */
        leaq    (%r11,%r10), %r15           /* 8*((1*n + 1)*n)      */
        leaq    (%rdx,%r15), %rax           /* &src[1][1][0]        */
        leaq    (%rcx,%r15), %r14           /* &dst[1][1][0]        */
        movq    %rax, %rbx
        subq    %r11, %rbx                  /* &src[0][1][0]        */
        leaq    (%rax,%r11), %rbp           /* &src[2][1][0]        */
        movq    %rax, %r12
        subq    %r10, %r12                  /* &src[1][0][0]        */
        leaq    (%rax,%r10), %r13           /* &src[1][2][0]        */

        leaq    -2(%rsi), %r8               /* n-2 i-iterations     */
.Li:
        leaq    -2(%rsi), %r9               /* n-2 j-iterations     */
.Lj:
        /* ---- k = 1, 5, 9, ... : four interior points at a time ---- */
        movq    $1, %r10                    /* k = 1                */
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        incq    %r11                    /* 1 + ((n-2) & -4) = vector end */
        cmpq    %r11, %r10
        jae     .Lscalar_in
        .p2align 4
.Lvector:
        vmovupd (%rax,%r10,8), %ymm0        /* c = A[i][j][k..k+3]  */
        vaddpd  %ymm0, %ymm0, %ymm1         /* c + c                */
        vmovupd (%rbp,%r10,8), %ymm2        /* A[i+1][j][k...]      */
        vsubpd  %ymm1, %ymm2, %ymm2         /* - (c + c)            */
        vaddpd  (%rbx,%r10,8), %ymm2, %ymm2 /* + A[i-1][j][k...]    -> d_i */
        vmovupd (%r13,%r10,8), %ymm3        /* A[i][j+1][k...]      */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r12,%r10,8), %ymm3, %ymm3 /* + A[i][j-1][k...]    -> d_j */
        vaddpd  %ymm3, %ymm2, %ymm2         /* d_i + d_j            */
        vmovupd 8(%rax,%r10,8), %ymm3       /* A[i][j][k+1...]      */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3 /* + A[i][j][k-1...]  -> d_k */
        vaddpd  %ymm3, %ymm2, %ymm2         /* (d_i + d_j) + d_k    */
        vmulpd  %ymm15, %ymm2, %ymm2        /* 0.125 * ...          */
        vaddpd  %ymm0, %ymm2, %ymm2         /* c + 0.125 * (...)    */
        vmovupd %ymm2, (%r14,%r10,8)        /* store B[i][j][k..k+3] */
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lvector

/* ---- scalar tail: n - 1 - ((n-2) & -4) points along k ------------ */
.Lscalar_in:
        leaq    -1(%rsi), %r11              /* exclusive bound: k < n-1 */
        .p2align 4
.Lscalar:
        cmpq    %r11, %r10
        jae     .Lknext
        vmovsd  (%rax,%r10,8), %xmm0        /* c = A[i][j][k]       */
        vaddsd  %xmm0, %xmm0, %xmm1         /* c + c                */
        vmovsd  (%rbp,%r10,8), %xmm2        /* A[i+1][j][k]         */
        vsubsd  %xmm1, %xmm2, %xmm2         /* - (c + c)            */
        vaddsd  (%rbx,%r10,8), %xmm2, %xmm2 /* + A[i-1][j][k]  -> d_i */
        vmovsd  (%r13,%r10,8), %xmm3        /* A[i][j+1][k]         */
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r12,%r10,8), %xmm3, %xmm3 /* + A[i][j-1][k]  -> d_j */
        vaddsd  %xmm3, %xmm2, %xmm2         /* d_i + d_j            */
        vmovsd  8(%rax,%r10,8), %xmm3       /* A[i][j][k+1]         */
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3 /* + A[i][j][k-1] -> d_k */
        vaddsd  %xmm3, %xmm2, %xmm2         /* (d_i + d_j) + d_k    */
        vmulsd  .LC0(%rip), %xmm2, %xmm2    /* 0.125 * ...          */
        vaddsd  %xmm0, %xmm2, %xmm2         /* c + 0.125 * (...)    */
        vmovsd  %xmm2, (%r14,%r10,8)        /* store B[i][j][k]     */
        incq    %r10
        jmp     .Lscalar

/* ---- next (i, j) -------------------------------------------------- */
.Lknext:
        /* all six line pointers move to j + 1 : add 8*n */
        leaq    (%rax,%rsi,8), %rax
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%rbp,%rsi,8), %rbp
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r13,%rsi,8), %r13
        leaq    (%r14,%rsi,8), %r14
        decq    %r9
        jnz     .Lj

        /* the pointers now sit on j = n-1; the next i-row starts at
           j = 1, i.e. the move is 8*n*n + 8*n - (n-1)*8*n = 16*n  */
        leaq    (,%rsi,8), %r10             /* 8*n                  */
        leaq    (%r10,%r10), %r10           /* 16*n                 */
        addq    %r10, %rax
        addq    %r10, %rbx
        addq    %r10, %rbp
        addq    %r10, %r12
        addq    %r10, %r13
        addq    %r10, %r14
        decq    %r8
        jnz     .Li

        /* next half-step: source <-> destination */
        movq    %rdx, %r10
        movq    %rcx, %rdx
        movq    %r10, %rcx
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 16
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
