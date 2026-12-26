.section .text
.globl dot
.type dot, @function
dot:
    /* 
     * double dot(long n, const double *x, const double *y)
     * System V AMD64 ABI:
     *   rdi = n
     *   rsi = x
     *   rdx = y
     * Return: xmm0
     */

    /* Handle small n (1-3) with scalar loop */
    cmpq    $3, %rdi
    jle     .L_scalar_cleanup

    /* Main vector loop: process 4 doubles (256 bits) per iteration */
    vxorpd  %ymm0, %ymm0, %ymm0          # Zero accumulator (ymm0)
    movq    %rdi, %rcx
    shrq    $2, %rcx                     # rcx = n / 4 (iteration count)
    testq   %rcx, %rcx
    je      .L_remainder                 # n < 4 handled above, but safety check

.L_vector_loop:
    vmovupd (%rsi), %ymm1                # Load 4 doubles from x
    vmovupd (%rdx), %ymm2                # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1          # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0          # acc += x*y
    addq    $32, %rsi                    # Advance x pointer (4 * 8)
    addq    $32, %rdx                    # Advance y pointer
    decq    %rcx
    jne     .L_vector_loop

.L_remainder:
    /* Handle remaining 0-3 elements */
    andq    $3, %rdi                     # rdi = n % 4
    je      .L_hadd                      # No remainder

    /* Scalar cleanup for remainder */
    vxorpd  %xmm1, %xmm1, %xmm1          # Zero scalar accumulator
.L_scalar_loop:
    vmovsd  (%rsi), %xmm2                # Load x[i]
    vmovsd  (%rdx), %xmm3                # Load y[i]
    vmulsd  %xmm3, %xmm2, %xmm2          # xmm2 = x[i] * y[i]
    vaddsd  %xmm2, %xmm1, %xmm1          # Scalar sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .L_scalar_loop

    /* Add scalar remainder to vector accumulator (low 64 bits of ymm0) */
    vaddsd  %xmm1, %xmm0, %xmm0

.L_hadd:
    /* Horizontal reduction of ymm0 (4 doubles) -> xmm0 (1 double) */
    vextractf128 $1, %ymm0, %xmm1        # Extract high 128 bits (elements 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0          # Add high to low (elements 0,1) + (2,3)
    vhaddpd %xmm0, %xmm0                 # Horizontal add: xmm0[0] = sum of all 4
    ret

.L_scalar_cleanup:
    /* Entry for n <= 3 */
    vxorpd  %xmm0, %xmm0, %xmm0          # Zero result
    testq   %rdi, %rdi
    je      .L_return                    # Should not happen (n >= 1), but safe

.L_scalar_loop_entry:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .L_scalar_loop_entry

.L_return:
    ret

.size dot, .-dot
