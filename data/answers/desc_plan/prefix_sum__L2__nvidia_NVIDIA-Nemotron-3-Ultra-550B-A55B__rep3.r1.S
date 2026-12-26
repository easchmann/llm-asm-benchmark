.section .text
.global prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* RDI = n, RSI = a, RDX = out */
    /* RAX = running sum (accumulator), initialize to 0 */
    xorq    %rax, %rax

    /* Compute pair count: RCX = n / 2 */
    movq    %rdi, %rcx
    shrq    $1, %rcx              /* RCX = n >> 1 */

    /* If no pairs, jump to scalar remainder */
    testq   %rcx, %rcx
    jz      .Lscalar

.Lvector_loop:
    /* Load 2 elements (16 bytes) from a into XMM0 */
    vmovdqu (%rsi), %xmm0

    /* Compute inclusive prefix sum within the pair:
     * XMM0 = [a0, a1]
     * XMM1 = XMM0 shifted left by 8 bytes -> [0, a0]
     * XMM0 = XMM0 + XMM1 -> [a0, a0+a1] */
    vmovdqa %xmm0, %xmm1
    vpslldq $8, %xmm1, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0

    /* Broadcast running sum (RAX) to both lanes of XMM1 */
    vmovq   %rax, %xmm1
    vpunpcklqdq %xmm1, %xmm1, %xmm1      /* XMM1 = [R, R] */

    /* Add running sum to the pair prefix sums */
    vpaddq  %xmm1, %xmm0, %xmm0   /* XMM0 = [a0+R, a0+a1+R] */

    /* Store result to out */
    vmovdqu %xmm0, (%rdx)

    /* Update running sum to the second element (high 64 bits of XMM0) */
    vpsrldq $8, %xmm0, %xmm0
    vmovq   %xmm0, %rax

    /* Advance pointers by 16 bytes (2 elements) */
    addq    $16, %rsi
    addq    $16, %rdx

    /* Decrement pair counter and loop */
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar:
    /* Handle odd element if n is odd */
    testq   $1, %rdi
    jz      .Ldone

    /* One element remains: load, add running sum, store */
    movq    (%rsi), %r8
    addq    %rax, %r8
    movq    %r8, (%rdx)

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
