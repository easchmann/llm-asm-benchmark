/* call-id: 214365 */
/* double nrm2(long n, const double *x)
 *   returns sqrt( sum_{i=0}^{n-1} x[i]*x[i] )
 *
 *   rdi = n   (>= 1)
 *   rsi = x
 *   xmm0 = result
 *
 * Strategy: 4 independent YMM accumulators over 16 elements per iteration,
 * then 4-element blocks, then a scalar tail; finally one horizontal reduction
 * and a single vsqrtsd.  Only SSE2/AVX/AVX2 encodings are used (no FMA,
 * no AVX-512).
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* zero the four accumulators (VEX xorpd also clears the upper lane) */
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovapd %ymm0, %ymm1
        vmovapd %ymm0, %ymm2
        vmovapd %ymm0, %ymm3

        xorl    %eax, %eax              /* i = 0 */

        /* ---------- main loop: 16 doubles per iteration ---------- */
        leaq    -15(%rdi), %rdx         /* limit = n - 15 */
        cmpq    $0, %rdx
        jle     .Lblk4_setup
        cmpq    %rdx, %rax
        jge     .Lblk4_setup

        .p2align 4
.Lblk16:
        vmovupd   (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmovupd 64(%rsi,%rax,8), %ymm6
        vmovupd 96(%rsi,%rax,8), %ymm7

        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        cmpq    %rdx, %rax
        jl      .Lblk16

        /* ---------- 4 doubles per iteration ---------- */
.Lblk4_setup:
        leaq    -3(%rdi), %rdx          /* limit = n - 3 */
        cmpq    $0, %rdx
        jle     .Lreduce
        cmpq    %rdx, %rax
        jge     .Lreduce

        .p2align 4
.Lblk4:
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rdx, %rax
        jl      .Lblk4

        /* ---------- horizontal reduction of the accumulators ---------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = partial sum of squares */

        /* ---------- scalar tail (0..3 elements, or all of a short vector) --- */
        cmpq    %rdi, %rax
        jge     .Ldone

        .p2align 4
.Ltail:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %rdi, %rax
        jl      .Ltail

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
