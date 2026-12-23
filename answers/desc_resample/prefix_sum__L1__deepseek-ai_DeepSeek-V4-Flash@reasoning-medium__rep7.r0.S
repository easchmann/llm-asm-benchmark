/* prefix_sum: Computes the inclusive prefix sum of an array. */
/* void prefix_sum(long n, const long *a, long *out) */
/* Uses SSE2 to process 4 elements at a time. */

.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor %r8, %r8               /* s = 0 */

    /* Process blocks of 4 */
    mov %rdi, %rcx
    shr $2, %rcx               /* rcx = n / 4 */
    test %rcx, %rcx
    jz .Lremainder

.Lloop4:
    /* Load 4 longs from a */
    movdqu (%rsi), %xmm0       /* xmm0 = [a0, a1, a2, a3] */

    /* Prefix sum within the block (SSE2) */
    movdqa %xmm0, %xmm1
    pslldq $8, %xmm1           /* shift left by 1 element (8 bytes) */
    paddq %xmm1, %xmm0         /* [a0, a0+a1, a1+a2, a2+a3] */

    movdqa %xmm0, %xmm1
    pslldq $16, %xmm1          /* shift left by 2 elements (16 bytes) */
    paddq %xmm1, %xmm0         /* [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* Update running sum s with the sum of this block */
    movdqa %xmm0, %xmm1
    pshufd $0xEE, %xmm1, %xmm1 /* move high 64-bit to low */
    movq %xmm1, %rax
    addq %rax, %r8             /* s += sum of block */

    /* Broadcast s to all lanes and add to prefix sums */
    movq %r8, %xmm2
    punpcklqdq %xmm2, %xmm2    /* [s, s] */
    paddq %xmm2, %xmm0

    /* Store the 4 results */
    movdqu %xmm0, (%rdx)

    /* Advance pointers and loop */
    addq $32, %rsi
    addq $32, %rdx
    dec %rcx
    jnz .Lloop4

.Lremainder:
    /* Handle remaining elements (n % 4) */
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Ldone

.Lloop_scalar:
    movq (%rsi), %rax
    addq %rax, %r8
    movq %r8, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    dec %rcx
    jnz .Lloop_scalar

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
.end
