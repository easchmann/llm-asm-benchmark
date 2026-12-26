    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* System V: rdi = n, rsi = x, result returned in xmm0. */

    vxorpd  %ymm0, %ymm0, %ymm0       /* 4-lane accumulator = 0 */

    movq    %rdi, %rax
    andq    $-4, %rax                  /* rax = n & ~3 : # of vector elements */
    xorl    %ecx, %ecx                 /* i = 0 */
    testq   %rax, %rax
    je      .Lreduce                   /* n < 4 -> skip vector part */

    .p2align 4
.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm2       /* ymm2 = x[i..i+3] (unaligned) */
    vmulpd  %ymm2, %ymm2, %ymm2        /* ymm2 = x[i..i+3] * x[i..i+3]   */
    vaddpd  %ymm2, %ymm0, %ymm0        /* accumulate                     */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Lreduce:
    /* horizontal sum of the four accumulator lanes into xmm0[0] */
    vextractf128 $1, %ymm0, %xmm2      /* xmm2 = upper 128 bits of ymm0  */
    vaddpd  %xmm2, %xmm0, %xmm0        /* [a0+a2, a1+a3]                 */
    vpermilpd $1, %xmm0, %xmm2         /* swap the two lanes             */
    vaddpd  %xmm2, %xmm0, %xmm0        /* xmm0[0] = a0+a1+a2+a3          */

.Lscalar:
    /* scalar tail: i = n & ~3 .. n-1 */
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm3       /* xmm3 = x[i]                    */
    vmulsd  %xmm3, %xmm3, %xmm3        /* xmm3 = x[i] * x[i]             */
    vaddsd  %xmm3, %xmm0, %xmm0        /* s += x[i] * x[i]               */
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0        /* result = sqrt(s) in xmm0       */
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
