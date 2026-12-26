/* prefix_sum: compute prefix sums of a long array */
.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    pushq %r12              /* save callee-saved register */

    xorl %r12d, %r12d       /* S = 0 (running scalar sum) */

    /* number of 2-element blocks */
    movq %rdi, %rcx
    shrq $1, %rcx           /* rcx = n/2 */

    testq %rcx, %rcx
    jz .L_scalar_tail       /* if no full blocks, go to scalar tail */

.L_vector_loop:
    /* load two 64-bit integers from a */
    movdqu (%rsi), %xmm0    /* xmm0 = [a0, a1] */

    /* compute prefix sum within this 128-bit pair */
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1        /* xmm1 = [0, a0] */
    paddq %xmm1, %xmm0      /* xmm0 = [a0, a0+a1] */

    /* extract sum of this block (high qword) */
    movdqa %xmm0, %xmm2
    psrldq $8, %xmm2        /* xmm2 = [a0+a1, 0] */
    movq %xmm2, %r11        /* r11 = a0+a1 */

    /* broadcast S to both 64-bit lanes and add to prefix */
    movq %r12, %xmm3        /* xmm3 = [S, 0] */
    pshufd $0x44, %xmm3, %xmm3 /* xmm3 = [S, S] */
    paddq %xmm3, %xmm0      /* xmm0 = [S+a0, S+a0+a1] */

    /* store result to out */
    movdqu %xmm0, (%rdx)

    /* update running sum S */
    addq %r11, %r12

    /* advance pointers and loop */
    addq $16, %rsi          /* a += 2*8 */
    addq $16, %rdx          /* out += 2*8 */
    decq %rcx
    jnz .L_vector_loop

.L_scalar_tail:
    /* handle possible leftover element (n % 2) */
    movq %rdi, %rcx
    andl $1, %ecx
    testq %rcx, %rcx
    jz .L_done

    /* process remaining single element */
    movq (%rsi), %rax
    addq %rax, %r12
    movq %r12, (%rdx)

.L_done:
    popq %r12
    ret

.size prefix_sum, .-prefix_sum
