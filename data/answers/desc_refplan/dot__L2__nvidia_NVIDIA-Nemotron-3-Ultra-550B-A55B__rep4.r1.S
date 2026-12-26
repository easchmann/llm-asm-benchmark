.code64
.section .text
.globl dot
.type dot, @function
dot:
    /* Arguments:
     *   %rdi = n (long)
     *   %rsi = x (const double *)
     *   %rdx = y (const double *)
     * Return: %xmm0 = double
     */

    /* %rax = n & -4 (vector loop limit) */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* %rcx = element index i */
    xorq    %rcx, %rcx

    /* Clear vector accumulator (4 doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce

    /* Load 4 doubles from x */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* Multiply by 4 doubles from y */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    /* Accumulate */
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lreduce:
    /* Reduce %ymm0 (4 lanes) to %xmm0 (1 lane) */
    vextractf128 $1, %ymm0, %xmm1      /* high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0   /* add high to low: lanes 0+2, 1+3 */
    vhaddpd      %xmm0, %xmm0, %xmm0   /* horizontal add: (0+2)+(1+3) -> lane 0 */

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* Scalar multiply-add for remainder elements */
    movsd   (%rsi,%rcx,8), %xmm1       /* xmm1 = x[i] */
    mulsd   (%rdx,%rcx,8), %xmm1       /* xmm1 *= y[i] */
    addsd   %xmm1, %xmm0               /* sum += x[i]*y[i] */

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
