/*
 * nrm2(long n, const double *x)
 * Returns the Euclidean norm ||x||_2 = sqrt(sum x[i]^2)
 *
 * x86-64 Linux, System V ABI
 * Uses AVX (256-bit) for main loop, SSE for tail
 */

    .globl nrm2
    .type nrm2, @function

nrm2:
    /*
     * Arguments:
     *   %rdi = n
     *   %rsi = x (pointer to double array)
     * Return:
     *   %xmm0 = sqrt(sum)
     */

    /* Move n to a register we can decrement */
    movq    %rdi, %rdx          /* %rdx = n (remaining count) */

    /* Zero out accumulators */
    vzeroupper                    /* clean up after we're done with AVX (we'll re-zero at end if needed, but we do vzeroupper at end) */
    /* Actually, let's set up accumulators */

    /* %ymm0 = main vector accumulator (4 doubles) */
    /* %xmm1 = tail accumulator (scalar) - we'll use SSE for tail */
    /* %xmm2 = temp for tail */

    /* Initialize vector accumulator to 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Initialize tail accumulator to 0 */
    vxorpd  %xmm1, %xmm1, %xmm1

    /* %rsi = x pointer, will advance through array */
    /* %rdx = remaining element count */

    /*
     * Main loop: process 4 doubles at a time using AVX
     * While %rdx >= 4:
     *   Load 4 doubles from [%rsi]
     *   Square each
     *   Accumulate into %ymm0
     *   Advance %rsi by 32 bytes
     *   Decrement %rdx by 4
     */
.Lmain_loop:
    cmpq    $4, %rdx
    jl      .Lmain_loop_done

    /* Load 4 doubles from current position */
    vmovapd (%rsi), %ymm2

    /* Square: ymm2 = ymm2 * ymm2 */
    vmulpd  %ymm2, %ymm2, %ymm2

    /* Accumulate: ymm0 = ymm0 + ymm2 */
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Advance pointer by 4 * 8 = 32 bytes */
    addq    $32, %rsi

    /* Decrement count by 4 */
    subq    $4, %rdx

    jmp     .Lmain_loop

.Lmain_loop_done:
    /*
     * %rdx now contains the remainder r (0 to 3)
     * Process tail elements scalar-wise
     */

    /*
     * Horizontal reduction of %ymm0 to get scalar sum
     * 
     * Step 1: Extract high 128 bits and add to low 128 bits
     *   vextractf128 $1, %ymm0, %xmm3  -> high 128 bits in xmm3
     *   vaddpd %xmm0, %xmm3, %xmm0     -> xmm0 = low128 + high128 (2 doubles)
     *
     * Step 2: Horizontal add of the 2 doubles in xmm0
     *   vshufpd $0x1, %xmm0, %xmm0, %xmm3  -> xmm3 = [elem1, elem0]
     *   vaddpd %xmm0, %xmm3, %xmm0          -> xmm0 = [elem0+elem1, elem0+elem1]
     *
     * After this, xmm0[0] = sum of all 4 partial sums
     */

    /* Extract high 128 bits of ymm0 */
    vextractf128 $1, %ymm0, %xmm3

    /* Add low and high halves: xmm0 = xmm0_low128 + xmm3 */
    vaddpd  %xmm3, %xmm0, %xmm0

    /* Now xmm0 has [s0+s2, s1+s3] where si are the original 4 lanes */
    /* Shuffle to swap lanes */
    vshufpd $0x1, %xmm0, %xmm0, %xmm3

    /* Add: xmm0 = xmm0 + xmm3 = [total, total] */
    vaddpd  %xmm3, %xmm0, %xmm0

    /*
     * Process tail: r = %rdx elements remaining
     * Use SSE scalar operations
     */
.Ltail_loop:
    cmpq    $1, %rdx
    jl      .Ltail_done

    /* Load one double from [%rsi] */
    vmovsd  (%rsi), %xmm2

    /* Square it: xmm2 = xmm2 * xmm2 */
    vmulsd  %xmm2, %xmm2, %xmm2

    /* Add to tail accumulator: xmm1 = xmm1 + xmm2 */
    vaddsd  %xmm2, %xmm1, %xmm1

    /* Advance pointer by 8 bytes */
    addq    $8, %rsi

    /* Decrement count */
    subq    $1, %rdx

    jmp     .Ltail_loop

.Ltail_done:
    /*
     * Add tail sum to main sum
     * xmm0 currently has [total_vector_sum, total_vector_sum]
     * We need to add the scalar tail sum
     * 
     * Use vaddsd to add only the scalar parts
     */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Compute square root */
    vsqrtsd %xmm0, %xmm0, %xmm0

    /* Clean up AVX state */
    vzeroupper

    /* Return: result in %xmm0 */
    ret

    .size nrm2, .-nrm2
