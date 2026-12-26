# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# A, B: n x n, row-major (element (i,j) at index i*n + j)
#
# System V AMD64 entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Inner loop is AVX (4 doubles per chunk), 4 chunks per iteration so that the
# four independent accumulator chains can hide FP latency for both the A-dot
# and the B-dot product.  Only SSE2/AVX/AVX2 code (no FMA3, no AVX-512).

    .text
    .p2align 4,,15
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx

    vmovapd %xmm0, %xmm12               /* alpha                    */
    vmovapd %xmm1, %xmm13               /* beta                     */

    movq    %rdi, %rbx
    shlq    $3, %rbx                    /* rbx = 8*n  (bytes/row)   */
    movq    %rdi, %r10                  /* r10 = rows remaining     */

    .p2align 4
.Lrow:
    /* ---- per-row accumulators ------------------------------- */
    vxorpd  %ymm0,  %ymm0,  %ymm0       /* A chains: ymm0,1,8,9     */
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm2,  %ymm2,  %ymm2       /* B chains: ymm2,3,10,11   */
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    vxorpd  %xmm7,  %xmm7,  %xmm7       /* scalar tail sums         */
    vxorpd  %xmm14, %xmm14, %xmm14

    xorq    %rdi, %rdi                  /* byte offset j*8 in row   */
    movq    %rbx, %r11
    shrq    $7, %r11                    /* full 16-element blocks   */
    testq   %r11, %r11
    je      .Lrest

    .p2align 4
.Lbig:
    vmovupd (%r8,%rdi),        %ymm4    /* x[j..j+3]                */
    vmovupd (%rsi,%rdi),       %ymm5    /* A row                    */
    vmovupd (%rdx,%rdi),       %ymm6    /* B row                    */
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 32(%r8,%rdi),      %ymm4
    vmovupd 32(%rsi,%rdi),     %ymm5
    vmovupd 32(%rdx,%rdi),     %ymm6
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    vmovupd 64(%r8,%rdi),      %ymm4
    vmovupd 64(%rsi,%rdi),     %ymm5
    vmovupd 64(%rdx,%rdi),     %ymm6
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm8, %ymm8
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm10,%ymm10

    vmovupd 96(%r8,%rdi),      %ymm4
    vmovupd 96(%rsi,%rdi),     %ymm5
    vmovupd 96(%rdx,%rdi),     %ymm6
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm9, %ymm9
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm11,%ymm11

    addq    $128, %rdi
    decq    %r11
    jnz     .Lbig

    /* ---- 4-wide leftovers ----------------------------------- */
    .p2align 4
.Lrest:
    movq    %rbx, %r11
    subq    %rdi, %r11                  /* bytes still to do        */
    cmpq    $32, %r11
    jb      .Lsclr

    vmovupd (%r8,%rdi),  %ymm4
    vmovupd (%rsi,%rdi), %ymm5
    vmovupd (%rdx,%rdi), %ymm6
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    addq    $32, %rdi
    jmp     .Lrest

    /* ---- scalar tail ---------------------------------------- */
    .p2align 4
.Lsclr:
    cmpq    %rbx, %rdi
    jae     .Lrowend

    vmovsd  (%r8,%rdi),  %xmm4
    vmovsd  (%rsi,%rdi), %xmm5
    vmovsd  (%rdx,%rdi), %xmm6
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    vmulsd  %xmm6, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm14, %xmm14
    addq    $8, %rdi
    jmp     .Lsclr

    /* ---- finish this row ------------------------------------ */
.Lrowend:
    vaddpd  %ymm8,  %ymm0, %ymm0
    vaddpd  %ymm9,  %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0       /* 8 partial sums of A*x    */
    vaddpd  %ymm10, %ymm2, %ymm2
    vaddpd  %ymm11, %ymm3, %ymm3
    vaddpd  %ymm3,  %ymm2, %ymm2       /* 8 partial sums of B*x    */

    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0        /* tmp[i]  = sum A*x        */

    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm14, %xmm2, %xmm2       /* sum B*x                  */

    vmovsd  %xmm0, (%rcx)              /* tmp[i]                   */
    vmulsd  %xmm12, %xmm0, %xmm0       /* alpha * tmp[i]           */
    vmulsd  %xmm13, %xmm2, %xmm2       /* beta  * (B*x)[i]         */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)               /* y[i]                     */

    addq    $8, %rcx
    addq    $8, %r9
    addq    %rbx, %rsi                 /* next row of A            */
    addq    %rbx, %rdx                 /* next row of B            */
    decq    %r10
    jnz     .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
