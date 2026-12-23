/* prefix_sum.S - SSE2 implementation of inclusive prefix sum */

.text
.globl prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* Arguments:
     *   RDI = n (number of elements)
     *   RSI = a (input array)
     *   RDX = out (output array)
     */

    /* Compute vector loop count (n/2) and remainder (n%2) */
    mov     %rdi, %rax
    shr     $1, %rax
    mov     %rax, %r9          /* R9 = n_vec (pairs) */
    mov     %rdi, %r10
    and     $1, %r10           /* R10 = n_rem (0 or 1) */

    /* Initialize running sum to 0 */
    xor     %r8, %r8

    /* Vector loop: process 2 elements per iteration */
.Lvector_loop:
    test    %r9, %r9
    jz      .Lscalar_loop

    /* Load 2 elements (16 bytes) from input */
    movdqu  (%rsi), %xmm0

    /* Inclusive scan on the two elements */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1          /* shift left by 8 bytes: (0, a0) */
    paddq   %xmm0, %xmm1       /* xmm1 = (a0, a0+a1) */

    /* Broadcast running sum to both elements */
    movq    %r8, %xmm0
    punpcklqdq %xmm0, %xmm0    /* xmm0 = (r8, r8) */

    /* Add running sum to scanned values */
    paddq   %xmm1, %xmm0       /* xmm0 = (a0+r8, a0+a1+r8) */

    /* Store result to output */
    movdqu  %xmm0, (%rdx)

    /* Update running sum with last element of this chunk (element 1) */
    psrldq  $8, %xmm0          /* shift right by 8 bytes: (0, a0+a1+r8) */
    movq    %xmm0, %r8         /* extract low 64 bits (which is the high element) */

    /* Advance pointers and decrement counter */
    add     $16, %rsi
    add     $16, %rdx
    dec     %r9
    jnz     .Lvector_loop

    /* Scalar loop: handle remainder element (if n is odd) */
.Lscalar_loop:
    test    %r10, %r10
    jz      .Ldone

    mov     (%rsi), %rax
    add     %rax, %r8
    mov     %r8, (%rdx)

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
