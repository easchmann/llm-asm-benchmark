.section .text
.globl dot
.type dot, @function
dot:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = x (const double *)
     *   rdx = y (const double *)
     * Return: xmm0 = double
     */

    /* rax = n & -4 (vector loop limit) */
    mov     rax, rdi
    and     rax, -4

    /* rcx = element index i */
    xor     rcx, rcx

    /* Clear vector accumulator (4 doubles) */
    vxorpd  ymm0, ymm0, ymm0

.Lvec_loop:
    cmp     rcx, rax
    jge     .Lreduce

    /* Load 4 doubles from x */
    vmovupd ymm1, (%rsi,%rcx,8)
    /* Multiply by 4 doubles from y */
    vmulpd  ymm1, ymm1, (%rdx,%rcx,8)
    /* Accumulate */
    vaddpd  ymm0, ymm0, ymm1

    add     rcx, 4
    jmp     .Lvec_loop

.Lreduce:
    /* Reduce ymm0 (4 lanes) to xmm0 (1 lane) */
    vextractf128 xmm1, ymm0, 1      /* high 128 bits */
    vaddpd       xmm0, xmm0, xmm1   /* add high to low: lanes 0+2, 1+3 */
    vhaddpd      xmm0, xmm0, xmm0   /* horizontal add: (0+2)+(1+3) -> lane 0 */

.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Ldone

    /* Scalar multiply-add for remainder elements */
    mulsd   xmm1, (%rsi,%rcx,8)     /* xmm1 = x[i] */
    mulsd   xmm1, (%rdx,%rcx,8)     /* xmm1 *= y[i] */
    addsd   xmm0, xmm1              /* sum += x[i]*y[i] */

    inc     rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
