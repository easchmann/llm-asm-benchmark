/* call-id: 359734 */
/* double nrm2(long n, const double *x)
 *   rdi = n, rsi = x  -> returns sqrt(sum x[i]^2) in xmm0
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* zero the four vector accumulators */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        xorq    %rcx, %rcx              /* i = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        leaq    -16(%rdi), %rdx         /* n - 16 */
        cmpq    %rdx, %rcx
        jg      .Ltail4_setup
        .p2align 4
.Lloop16:
        vmovupd   (%rsi,%rcx,8), %ymm4
        vmovupd 32(%rsi,%rcx,8), %ymm5
        vmovupd 64(%rsi,%rcx,8), %ymm6
        vmovupd 96(%rsi,%rcx,8), %ymm7

        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rcx
        cmpq    %rdx, %rcx
        jle     .Lloop16

.Ltail4_setup:
        /* ---- 4 doubles per iteration ---- */
        leaq    -4(%rdi), %rdx          /* n - 4 */
        cmpq    %rdx, %rcx
        jg      .Lreduce
        .p2align 4
.Lloop4:
        vmovupd (%rsi,%rcx,8), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rcx
        cmpq    %rdx, %rcx
        jle     .Lloop4

.Lreduce:
        /* ---- horizontal reduction of ymm0..ymm3 ---- */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar tail ---- */
        cmpq    %rdi, %rcx
        jge     .Ldone
        .p2align 4
.Lloop1:
        vmovsd  (%rsi,%rcx,8), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop1

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret
        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
