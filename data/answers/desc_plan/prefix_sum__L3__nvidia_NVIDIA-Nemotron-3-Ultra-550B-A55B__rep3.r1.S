.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /*--------------------------------------------------------------
     * Arguments (System V AMD64 ABI):
     *   RDI = n (long)
     *   RSI = a (const long*)
     *   RDX = out (long*)
     *--------------------------------------------------------------*/

    /* R10 = n & 1  (1 if odd, 0 if even) */
    mov     %rdi, %r10
    and     $1, %r10

    /* RDI = (n - R10) / 2  -> number of 2‑element pairs */
    sub     %r10, %rdi
    shr     $1, %rdi

    /* R8 = running prefix sum (scalar), initially 0 */
    xor     %r8, %r8

    /*--------------------------------------------------------------
     * Main loop: process two elements per iteration using SSE2
     * Guard: skip loop entirely when pair count is zero.
     *--------------------------------------------------------------*/
    test    %rdi, %rdi
    jz      .Lodd_check

.Lpair_loop:
    /* Load 2 elements (16 bytes) from a */
    movdqu  (%rsi), %xmm0

    /* Inclusive prefix sum inside the pair:
     * xmm0 = [a0, a1]
     * xmm1 = [0, a0]   (psrldq shifts right by 8 bytes)
     * xmm0 = [a0, a0+a1] */
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1
    paddq   %xmm1, %xmm0

    /* Add running sum to both lanes:
     * xmm1 = [running, running] */
    movq    %r8, %xmm1
    punpcklqdq %xmm1, %xmm1
    paddq   %xmm1, %xmm0

    /* Store 2 results to out */
    movdqu  %xmm0, (%rdx)

    /* Update running sum = second element of xmm0 (high 64 bits) */
    movhlps %xmm0, %xmm1        /* xmm1[63:0] = xmm0[127:64] */
    movq    %xmm1, %r8

    /* Advance pointers by 16 bytes (2 elements) */
    add     $16, %rsi
    add     $16, %rdx

    /* Loop counter */
    dec     %rdi
    jnz     .Lpair_loop

    /*--------------------------------------------------------------
     * Tail: handle last element if n was odd
     *--------------------------------------------------------------*/
.Lodd_check:
    test    %r10, %r10
    jz      .Ldone

    /* Load last element, add running sum, store */
    mov     (%rsi), %rax
    add     %r8, %rax
    mov     %rax, (%rdx)

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
