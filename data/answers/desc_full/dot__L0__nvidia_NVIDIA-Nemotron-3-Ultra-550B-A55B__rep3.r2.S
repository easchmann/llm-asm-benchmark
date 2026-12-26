.section .text
.globl dot
.type dot, @function
dot:
    /*
     * double dot(long n, const double *x, const double *y)
     * System V AMD64 ABI:
     *   rdi = n (signed 64-bit, n >= 1)
     *   rsi = x (const double*)
     *   rdx = y (const double*)
     * Return: xmm0 (low 64 bits = result)
     */

    /* If n <= 3, use simple scalar loop */
    cmpq    $3, %rdi
    jle     .L_scalar_only

    /* n >= 4: Vectorized loop (4 doubles per iteration, 256-bit YMM) */
    vxorpd  %ymm0, %ymm0, %ymm0          # Zero 4-lane accumulator (ymm0)

    movq    %rdi, %rcx
    shrq    $2, %rcx                     # rcx = n / 4 (number of vector iterations)
    testq   %rcx, %rcx
    je      .L_remainder                 # Should not happen for n>=4, but safe

.L_vector_loop:
    vmovupd (%rsi), %ymm1                # Load 4 doubles from x
    vmovupd (%rdx), %ymm2                # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1          # ymm1 = x * y (element-wise)
    vaddpd  %ymm1, %ymm0, %ymm0          # Accumulate into ymm0
    addq    $32, %rsi                    # Advance x by 4*8 bytes
    addq    $32, %rdx                    # Advance y by 4*8 bytes
    decq    %rcx
    jne     .L_vector_loop

.L_remainder:
    /* Handle remaining 0-3 elements (n % 4) */
    andq    $3, %rdi                     # rdi = n % 4
    je      .L_reduce                    # No remainder, go to horizontal reduction

    /* Scalar cleanup for 1-3 remaining elements */
    vxorpd  %xmm1, %xmm1, %xmm1          # Zero scalar accumulator (xmm1)
.L_scalar_rem_loop:
    vmovsd  (%rsi), %xmm2                # Load x[i]
    vmovsd  (%rdx), %xmm3                # Load y[i]
    vmulsd  %xmm3, %xmm2, %xmm2          # xmm2 = x[i] * y[i]
    vaddsd  %xmm2, %xmm1, %xmm1          # Accumulate scalar sum in xmm1
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .L_scalar_rem_loop

    /* Add scalar remainder sum to lane 0 of vector accumulator */
    vaddsd  %xmm1, %xmm0, %xmm0

.L_reduce:
    /* Horizontal reduction of ymm0 (4 doubles) -> xmm0 (single double) */
    /* ymm0 = [a0, a1, a2, a3] */
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [a2, a3] (high 128 bits)
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0          # xmm0 = [ (a0+a2)+(a1+a3), ... ] -> low 64 bits = total sum
    ret

.L_scalar_only:
    /* Entry for n = 1, 2, 3 */
    vxorpd  %xmm0, %xmm0, %xmm0          # Zero result
.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1          # xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0          # Accumulate
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .L_scalar_loop
    ret

.size dot, .-dot
