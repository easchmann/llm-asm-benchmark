    .text
    .globl  nrm2
    .type   nrm2, @function

/* double nrm2(long n, const double *x)
 *   rdi = n, rsi = x
 *   returns sqrt(sum x[i]^2) in xmm0
 */
nrm2:
    vxorpd      %xmm0, %xmm0, %xmm0     /* accumulator 0 (scalar/low lane) */
    vxorpd      %xmm1, %xmm1, %xmm1
    vxorpd      %xmm2, %xmm2, %xmm2
    vxorpd      %xmm3, %xmm3, %xmm3

    testq       %rdi, %rdi
    jle         .Lfinish                /* n <= 0 -> 0.0 (defensive) */

    xorq        %rax, %rax              /* index i = 0 */

    /* ---- main loop: 16 doubles per iteration (4 x ymm) ---- */
    movq        %rdi, %rcx
    andq        $-16, %rcx              /* rcx = n rounded down to mult of 16 */
    jz          .Ltail8

.Lloop16:
    vmovupd     (%rsi,%rax,8),    %ymm4
    vmovupd     32(%rsi,%rax,8),  %ymm5
    vmovupd     64(%rsi,%rax,8),  %ymm6
    vmovupd     96(%rsi,%rax,8),  %ymm7

    vfmadd231pd %ymm4, %ymm4, %ymm0
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3

    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

.Ltail8:
    /* combine the four ymm accumulators into ymm0 */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

    /* ---- 4 doubles at a time ---- */
    movq        %rdi, %rcx
    andq        $-4, %rcx
    cmpq        %rcx, %rax
    jae         .Lreduce

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm4
    vfmadd231pd %ymm4, %ymm4, %ymm0
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lloop4

.Lreduce:
    /* horizontal sum of ymm0 -> xmm0 (scalar in low lane) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    /* ---- scalar remainder (0..3 elements) ---- */
    cmpq        %rdi, %rax
    jae         .Lfinish

.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm4
    vfmadd231sd %xmm4, %xmm4, %xmm0
    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Lloop1

.Lfinish:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
