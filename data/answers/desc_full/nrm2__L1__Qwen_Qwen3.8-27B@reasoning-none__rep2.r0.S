/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i] * x[i])
 *
 * System V AMD64 ABI:
 *   arg1 (rdi): n
 *   arg2 (rsi): x
 *   return value: xmm0
 */

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /*
     * Arguments:
     *   rdi = n
     *   rsi = x (pointer to array of doubles)
     *
     * We'll use SSE2 to process elements. Each double is 8 bytes.
     * We can load 2 doubles at a time with movupd (unaligned) or movup.
     *
     * Strategy:
     * - Use a loop that processes as many elements as possible.
     * - Use SSE2 to handle 2 doubles per iteration in the main loop.
     * - Handle remaining elements (0, 1, or 2) in a remainder loop or inline.
     *
     * Let's use a simple approach:
     * - Initialize sum = 0.0 in xmm0
     * - Main loop: process 2 elements at a time (8 bytes = 2 doubles)
     *   Actually, we can load 4 doubles (16 bytes) at a time with xmm registers for efficiency.
     *   But let's keep it simple and correct.
     *
     * Let's do:
     * - Accumulate in xmm0 as the sum of squares.
     * - Main loop handles chunks of 4 doubles (16 bytes) using 2 xmm loads per iteration? 
     *   Actually, we can load 4 doubles into two xmm registers and add them squared.
     *
     * Let me think about a cleaner approach:
     *
     * We'll use a single accumulator in xmm0.
     * In each iteration of the main loop, we process 2 doubles:
     *   - Load 2 doubles from x into an xmm register
     *   - Square them (mulpd)
     *   - Add to accumulator (addpd)
     *
     * But that's only 2 per iteration. We can do 4 per iteration by using 2 xmm registers:
     *   - Load 4 doubles into xmm1 and xmm2 (2 each)
     *   - Square each
     *   - Add the results together and to accumulator
     *
     * Actually, let's just do a simple loop with 2 doubles per iteration. It's clear and correct.
     *
     * Wait, even simpler: process one double at a time? That's the simplest but slowest.
     * Let's do 2 at a time using SSE2.
     *
     * Plan:
     * 1. Set up:
     *    - xmm0 = 0.0 (accumulator for sum of squares)
     *    - r10 = x pointer (copy of rsi)
     *    - rcx = n (copy of rdi)
     *
     * 2. Main loop: while n >= 2:
     *    - Load 2 doubles from [r10] into xmm1
     *    - Multiply xmm1 by itself: mulpd xmm1, xmm1
     *    - Add to accumulator: addpd xmm0, xmm1
     *    - Advance r10 by 16 bytes
     *    - Decrement n by 2
     *
     * 3. If n == 1:
     *    - Load 1 double from [r10] into xmm1 (we only care about the low double)
     *    - Multiply by itself
     *    - Add to accumulator (only the low element matters)
     *
     * 4. Take square root: sqrtsd xmm0, xmm0 (we only need the low double)
     * 5. Return in xmm0
     *
     * Let me refine:
     */

    mov     r10, rsi          # r10 = x
    mov     rcx, rdi          # rcx = n
    xorps   xmm0, xmm0        # xmm0 = 0.0 (accumulator)

    # Main loop: process 2 doubles at a time
    # We need at least 2 elements left
.loop_start:
    cmp     rcx, 2
    jle     .loop_end         # if n < 2, exit main loop

    # Load 2 doubles (16 bytes) from r10
    movupd  xmm1, [r10]
    
    # Square each element
    mulpd   xmm1, xmm1
    
    # Add to accumulator
    addpd   xmm0, xmm1
    
    # Advance pointer by 16 bytes
    add     r10, 16
    
    # Decrement count by 2
    sub     rcx, 2
    
    jmp     .loop_start

.loop_end:
    # Handle remaining element(s): rcx is now 0 or 1
    cmp     rcx, 1
    je      .one_left
    
    # rcx == 0, no remaining elements
    jmp     .done

.one_left:
    # Load one double (8 bytes) from r10
    # We load it into an xmm register, but only use the low double
    movsd   xmm1, [r10]
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1

.done:
    # Take square root of the sum
    sqrtsd  xmm0, xmm0
    
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
