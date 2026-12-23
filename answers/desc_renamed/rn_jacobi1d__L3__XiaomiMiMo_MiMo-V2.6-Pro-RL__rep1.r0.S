        .text
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function

/*
 * void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 * System V AMD64: rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * repeats reps times:
 *   for i = 1 .. len-2:  w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0
 *   for i = 1 .. len-2:  u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0
 *
 * The first sweep only reads u and writes w, the second only reads w (already
 * updated) and writes u, so no value is ever needed after being overwritten.
 * w[0], w[len-1], u[0], u[len-1] are never written.
 *
 * Register allocation:
 *   r13 = N   = len-2   (number of interior elements)
 *   r14 = C   = N/4     (number of 4-element AVX chunks)
 *   r15 = 4*C           (elements processed by the vector loop)
 *   rcx = reps counter
 *   rdi = w base, rdx = u base   (never changed)
 *   r8  = destination pointer, r9 = source base for the current sweep,
 *   r10 = chunk counter, r11 = scalar counter, ymm5/xmm5 = 3.0
 *
 * Safety of the reads: a 4-wide chunk starting at interior index i = 1+4t
 * reads u[4t .. 4t+5]; with t <= C-1 the highest index touched is 4C+1 and
 * 4C <= N = len-2, hence 4C+1 <= len-1.  Nothing is read out of bounds.
 */
avg3_sweeps:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    -2(%rcx), %r13          /* N   = len - 2              */
        movq    %r13, %r14
        shrq    $2, %r14                /* C   = N / 4                */
        leaq    0(,%r14,4), %r15        /* 4C  elements vectorised    */
        movq    %rsi, %rcx              /* rcx = reps                 */
        vmovupd .LC0(%rip), %ymm5       /* ymm5 = 3.0,3.0,3.0,3.0     */

        .p2align 4
.Lrep:
        /* ---------------- sweep 1: w[i] = avg3(u) ---------------- */
        leaq    8(%rdi), %r8            /* r8  = &w[1]                */
        movq    %rdx, %r9               /* r9  = &u[0]  (= u[i-1])    */
        movq    %r14, %r10
        testq   %r10, %r10
        je      .Lw_tail

        .p2align 4
.Lw_vec:
        vmovupd  (%r9), %ymm0           /* u[i-1 .. i+2]              */
        vmovupd  8(%r9), %ymm1          /* u[i   .. i+3]              */
        vmovupd  16(%r9), %ymm2         /* u[i+1 .. i+4]              */
        vaddpd   %ymm1, %ymm0, %ymm0    /* (a + b)                    */
        vaddpd   %ymm2, %ymm0, %ymm0    /* (a + b) + c                */
        vdivpd   %ymm5, %ymm0, %ymm0    /* / 3.0                      */
        vmovupd  %ymm0, (%r8)           /* w[i .. i+3]                */
        addq     $32, %r9
        addq     $32, %r8
        decq     %r10
        jne      .Lw_vec

.Lw_tail:                               /* remaining 0..3 elements    */
        movq     %r13, %r11
        subq     %r15, %r11             /* N - 4C                     */
        je       .Lw_done
        leaq     (%rdx,%r15,8), %r9     /* &u[4C]                     */
        leaq     8(%rdi,%r15,8), %r8    /* &w[1+4C]                   */
.Lw_scal:
        vmovsd   (%r9), %xmm0
        vaddsd   8(%r9), %xmm0, %xmm0
        vaddsd   16(%r9), %xmm0, %xmm0
        vdivsd   %xmm5, %xmm0, %xmm0
        vmovsd   %xmm0, (%r8)
        addq     $8, %r9
        addq     $8, %r8
        decq     %r11
        jne      .Lw_scal
.Lw_done:

        /* ---------------- sweep 2: u[i] = avg3(w) ---------------- */
        leaq    8(%rdx), %r8            /* r8  = &u[1]                */
        movq    %rdi, %r9               /* r9  = &w[0]  (= w[i-1])    */
        movq    %r14, %r10
        testq   %r10, %r10
        je      .Lu_tail

        .p2align 4
.Lu_vec:
        vmovupd  (%r9), %ymm0
        vmovupd  8(%r9), %ymm1
        vmovupd  16(%r9), %ymm2
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm2, %ymm0, %ymm0
        vdivpd   %ymm5, %ymm0, %ymm0
        vmovupd  %ymm0, (%r8)
        addq     $32, %r9
        addq     $32, %r8
        decq     %r10
        jne      .Lu_vec

.Lu_tail:
        movq     %r13, %r11
        subq     %r15, %r11
        je       .Lu_done
        leaq     (%rdi,%r15,8), %r9     /* &w[4C]                     */
        leaq     8(%rdx,%r15,8), %r8    /* &u[1+4C]                   */
.Lu_scal:
        vmovsd   (%r9), %xmm0
        vaddsd   8(%r9), %xmm0, %xmm0
        vaddsd   16(%r9), %xmm0, %xmm0
        vdivsd   %xmm5, %xmm0, %xmm0
        vmovsd   %xmm0, (%r8)
        addq     $8, %r9
        addq     $8, %r8
        decq     %r11
        jne      .Lu_scal
.Lu_done:

        decq     %rcx
        jne      .Lrep

        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbx
        ret

        .size   avg3_sweeps, .-avg3_sweeps

        .section .rodata
        .p2align 5
.LC0:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits
