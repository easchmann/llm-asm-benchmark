    .text
    .globl  dot
    .type   dot, @function

/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> RDI, x -> RSI, y -> RDX, result -> XMM0.
 *
 * Register usage:
 *   RCX        : remaining element count
 *   RSI        : current pointer into x
 *   RDX        : current pointer into y
 *   YMM0       : accumulator, four running partial sums (one per lane)
 *   YMM1/YMM2  : temporaries for the vector loop
 *   XMM1       : scalar/reduction temporary
 *   XMM3       : tail accumulator
 *
 * The main loop processes 4 doubles per iteration with 256-bit AVX
 * (vmovupd handles any alignment). The tail (n mod 4, 0..3 elements)
 * is handled with scalar AVX double instructions. All floating point
 * instructions are VEX-encoded, so no legacy-SSE/AVX state mixing
 * occurs. vzeroupper clears the upper YMM state before returning.
 */
dot:
    movq    %rdi, %rcx                  /* rcx = n                       */
    vxorpd  %ymm0, %ymm0, %ymm0         /* Intel: vxorpd ymm0,ymm0,ymm0
                                           acc = {0,0,0,0}               */
    vxorpd  %xmm3, %xmm3, %xmm3         /* Intel: vxorpd xmm3,xmm3,xmm3
                                           tail sum = 0                  */

    /* ---- main vector loop: while (rcx >= 4) ---- */
.Lloop4:
    cmpq    $4, %rcx
    jb      .Ltail
    vmovupd (%rsi), %ymm1               /* Intel: vmovupd ymm1,[rsi]
                                           x[i..i+3]                     */
    vmovupd (%rdx), %ymm2               /* Intel: vmovupd ymm2,[rdx]
                                           y[i..i+3]                     */
    vmulpd  %ymm2, %ymm1, %ymm1         /* Intel: vmulpd ymm1,ymm1,ymm2
                                           x[i..i+3] * y[i..i+3]         */
    vaddpd  %ymm1, %ymm0, %ymm0         /* Intel: vaddpd ymm0,ymm0,ymm1
                                           acc += product                */
    addq    $32, %rsi                   /* advance x by 4 doubles        */
    addq    $32, %rdx                   /* advance y by 4 doubles        */
    subq    $4, %rcx                    /* consumed 4 elements           */
    jmp     .Lloop4

    /* ---- scalar tail loop: 0..3 remaining elements ---- */
.Ltail:
    testq   %rcx, %rcx
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm1               /* Intel: vmovsd xmm1,[rsi] -> x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1        /* Intel: vmulsd xmm1,xmm1,[rdx]
                                           x[i] * y[i]                   */
    vaddsd  %xmm1, %xmm3, %xmm3         /* Intel: vaddsd xmm3,xmm3,xmm1
                                           tail += product               */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

    /* fold tail sum into lane 0 of the vector accumulator */
    vaddsd  %xmm3, %xmm0, %xmm0         /* Intel: vaddsd xmm0,xmm0,xmm3  */

    /* ---- final horizontal reduction ----
     * YMM0 = { A, B, C, D } where A..D are the four lane sums
     * (A also includes the scalar tail contribution).
     */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1       /* Intel: vextractf128 xmm1,ymm0,1
                                           xmm1 = {C, D}                 */
    vaddpd  %xmm1, %xmm0, %xmm0         /* Intel: vaddpd xmm0,xmm0,xmm1
                                           xmm0 = {A+C, B+D}             */
    vpermilpd $1, %xmm0, %xmm1          /* Intel: vpermilpd xmm1,xmm0,1
                                           xmm1 = {B+D, A+C}             */
    vaddsd  %xmm1, %xmm0, %xmm0         /* Intel: vaddsd xmm0,xmm0,xmm1
                                           low lane = (A+C) + (B+D)      */

    vzeroupper
    ret

    .size   dot, .-dot
