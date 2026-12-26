.section .text
.align 16
.globl dot
.type dot, @function
dot:
    /* %rdi = n (size_t/long)
     * %rsi = x (const double *)
     * %rdx = y (const double *)
     * Return sum in %xmm0
     */
    vxorpd %xmm0, %xmm0, %xmm0          # sum0 = 0
    vxorpd %xmm1, %xmm1, %xmm1          # sum1 = 0
    vxorpd %xmm2, %xmm2, %xmm2          # sum2 = 0
    vxorpd %xmm3, %xmm3, %xmm3          # sum3 = 0

    testq %rdi, %rdi
    jle .Lreturn_zero

    movq %rdi, %rcx                     # copy n to counter
    shrq $4, %rcx                       # rcx = n / 16 (4 registers * 2 doubles)
    jz .Ltail_vector                    # if n < 16, skip main vector loop

    .align 16
.Lvector_loop:
    # Load 4 vectors (4 * 2 = 8 doubles) from x
    vmovupd (%rsi), %xmm4
    vmovupd 16(%rsi), %xmm5
    vmovupd 32(%rsi), %xmm6
    vmovupd 48(%rsi), %xmm7

    # Load 4 vectors from y
    vmovupd (%rdx), %xmm8
    vmovupd 16(%rdx), %xmm9
    vmovupd 32(%rdx), %xmm10
    vmovupd 48(%rdx), %xmm11

    # Multiply and accumulate
    vmulpd %xmm8, %xmm4, %xmm4
    vmulpd %xmm9, %xmm5, %xmm5
    vmulpd %xmm10, %xmm6, %xmm6
    vmulpd %xmm11, %xmm7, %xmm7

    vaddpd %xmm4, %xmm0, %xmm0
    vaddpd %xmm5, %xmm1, %xmm1
    vaddpd %xmm6, %xmm2, %xmm2
    vaddpd %xmm7, %xmm3, %xmm3

    addq $64, %rsi                      # advance pointers by 64 bytes (8 doubles * 8 bytes)
    addq $64, %rdx

    decq %rcx
    jnz .Lvector_loop

.Ltail_vector:
    # Handle remaining elements in chunks of 2 (128-bit / 16 bytes)
    movq %rdi, %rcx
    andq $15, %rcx                      # rcx = n % 16
    shrq $1, %rcx                       # rcx = remaining / 2
    jz .Ltail_scalar

    .align 16
.Lvector_tail_loop:
    vmovupd (%rsi), %xmm4
    vmovupd (%rdx), %xmm5
    vmulpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    addq $16, %rsi
    addq $16, %rdx
    decq %rcx
    jnz .Lvector_tail_loop

.Ltail_scalar:
    testb $1, %dil                      # check if n is odd (1 element remaining)
    jz .Lhorizontal_sum

    vmovsd (%rsi), %xmm4
    vmulsd (%rdx), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

.Lhorizontal_sum:
    # Sum the 4 accumulator registers (xmm0..xmm3)
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm3, %xmm0, %xmm0

    # Horizontal sum of xmm0 (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0         # xmm0[0] = xmm0[0]+xmm0[1]
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
