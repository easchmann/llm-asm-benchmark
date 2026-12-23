/* jacobi1d — 3-point Jacobi stencil, two phases per time step:
     Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
     Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
   Boundaries A[0], A[n-1], B[0], B[n-1] are never written.
   GNU as, AT&T syntax, x86-64 System V. Uses AVX (SSE2 scalar tail). */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    leaq    -2(%rsi), %r11          /* r11 = 8*(n-2): byte offset of element n-2 */
    shlq    $3, %r11
    movq    %r11, %r10
    andq    $-32, %r10              /* r10 = 32*floor((n-2)/4): vector span */

    movsd   Lconst3(%rip), %xmm3    /* scalar divisor 3.0 */
    vbroadcastsd Lconst3(%rip), %ymm15

.Ltime_loop:
    /* ---------------- Phase 1: read A (rdx), write B (rcx) ---------------- */

    /* vector body: 4 doubles per iteration, offsets 32k */
    xorl    %r8d, %r8d
    jmp     .Lp1v_cmp
.Lp1v_body:
    vmovupd (%rdx,%r8), %ymm0       /* elements 4k   .. 4k+3 */
    vmovupd 8(%rdx,%r8), %ymm1      /* elements 4k+1 .. 4k+4 */
    vmovupd 16(%rdx,%r8), %ymm2     /* elements 4k+2 .. 4k+5 */
    vaddpd  %ymm1, %ymm0, %ymm0     /* (load0 + load1) */
    vaddpd  %ymm2, %ymm0, %ymm0     /* + load2, left-to-right association */
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r8)      /* store elements 4k+1 .. 4k+4 */
    addq    $32, %r8
.Lp1v_cmp:
    cmpq    %r10, %r8
    jb      .Lp1v_body

    /* scalar tail: elements 4*fv+1 .. n-2 (possibly none) */
    leaq    8(%r10), %r8
    jmp     .Lp1s_cmp
.Lp1s_body:
    movsd   -8(%rdx,%r8), %xmm0
    addsd   (%rdx,%r8), %xmm0
    addsd   8(%rdx,%r8), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx,%r8)
    addq    $8, %r8
.Lp1s_cmp:
    cmpq    %r11, %r8
    jbe     .Lp1s_body

    /* ---------------- Phase 2: read B (rcx), write A (rdx) ---------------- */

    /* vector body */
    xorl    %r8d, %r8d
    jmp     .Lp2v_cmp
.Lp2v_body:
    vmovupd (%rcx,%r8), %ymm0
    vmovupd 8(%rcx,%r8), %ymm1
    vmovupd 16(%rcx,%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r8)
    addq    $32, %r8
.Lp2v_cmp:
    cmpq    %r10, %r8
    jb      .Lp2v_body

    /* scalar tail */
    leaq    8(%r10), %r8
    jmp     .Lp2s_cmp
.Lp2s_body:
    movsd   -8(%rcx,%r8), %xmm0
    addsd   (%rcx,%r8), %xmm0
    addsd   8(%rcx,%r8), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdx,%r8)
    addq    $8, %r8
.Lp2s_cmp:
    cmpq    %r11, %r8
    jbe     .Lp2s_body

    /* repeat for one fewer time step (tsteps >= 1 guaranteed) */
    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
Lconst3:
    .double 3.0
