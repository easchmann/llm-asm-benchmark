.text
.globl dot
.type dot, @function

dot:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = x (const double*)
     *   rdx = y (const double*)
     * Return:
     *   xmm0 = sum(x[i] * y[i])
     */

    /* Vector loop counter: n / 4 */
    movq    %rdi, %rcx
    shrq    $2, %rcx

    /* Remainder: n % 4 */
    movq    %rdi, %r8
    andq    $3, %r8

    /* Clear vector accumulator (YMM0) and scalar accumulator (XMM1) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1

    /* Byte offset for memory access */
    xorq    %rax, %rax

.vector_loop:
    testq   %rcx, %rcx
    jz      .horiz_reduce

    /* Load 4 doubles from x and y (unaligned) */
    vmovupd (%rsi,%rax), %ymm3
    vmovupd (%rdx,%rax), %ymm4

    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Advance offset by 32 bytes (4 doubles) */
    addq    $32, %rax
    decq    %rcx
    jmp     .vector_loop

.horiz_reduce:
    /* Horizontal reduction of YMM0 (4 doubles) to XMM0 (1 double) */
    vextractf128 $1, %ymm0, %xmm2   /* High 128 bits -> XMM2 */
    vaddpd  %xmm2, %xmm0, %xmm0     /* Add low and high halves -> XMM0 (2 doubles) */
    vhaddpd %xmm0, %xmm0, %xmm0     /* Horizontal add within XMM0 -> both lanes hold total sum */

.tail_loop:
    testq   %r8, %r8
    jz      .done

    /* Scalar multiply-accumulate for remaining 1-3 elements */
    movsd   (%rsi,%rax), %xmm2
    mulsd   (%rdx,%rax), %xmm2
    addsd   %xmm2, %xmm1

    addq    $8, %rax
    decq    %r8
    jmp     .tail_loop

.done:
    /* Combine vector sum (in xmm0) and tail sum (in xmm1) */
    vaddsd  %xmm1, %xmm0, %xmm0
    ret

.size dot, .-dot
