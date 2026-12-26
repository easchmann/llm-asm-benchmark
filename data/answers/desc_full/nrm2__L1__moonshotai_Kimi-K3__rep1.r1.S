    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function

/* double nrm2(long n, const double *x)
   n  -> %rdi
   x  -> %rsi
   return value -> %xmm0                              */
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0       /* vector accumulator = 0            */
    xorl    %eax, %eax                /* i = 0                             */
    movq    %rdi, %rcx
    andq    $-4, %rcx                 /* rcx = n rounded down to mult of 4 */
    cmpq    $4, %rdi
    jb      .Lreduce                  /* skip vector loop if n < 4         */

    .p2align 4
.Lloop4:                              /* process 4 doubles per iteration   */
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1       /* x[i]^2                            */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate                        */
    addq    $4, %rax
    cmpq    %rax, %rcx
    jne     .Lloop4

.Lreduce:                             /* horizontal sum of ymm0 -> xmm0    */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       /* [a+c, b+d]                        */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       /* scalar sum in low lane            */

    cmpq    %rdi, %rax                /* computes %rax - %rdi              */
    jae     .Lsqrt                    /* skip tail only if i >= n          */

    .p2align 4
.Lloop1:                              /* scalar remainder                  */
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rax, %rdi
    jne     .Lloop1

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       /* return sqrt(s)                    */
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
