/* prefix_sum: compute inclusive prefix sum of n 64-bit longs */
/* void prefix_sum(long n, const long *a, long *out) */
/* System V AMD64 ABI: n in %rdi, a in %rsi, out in %rdx */

.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Save callee-saved registers we will use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14    /* r14 = n */
    movq %rsi, %r12    /* r12 = a (input pointer) */
    movq %rdx, %r13    /* r13 = out (output pointer) */

    /* Handle n == 1 separately (avoid loop overhead) */
    cmpq $1, %r14
    je .Ldone_simple

.Ldone_simple:
    movq (%r12), %rax
    movq %rax, (%r13)
    retq

    /* For n >= 2, use a loop. */
    /* We'll process element by element for simplicity, but could vectorize. */
    /* Actually, let's use a simple scalar loop for correctness, 
       but the problem says we may use SSE2/AVX. Let's do a simple loop. */

    /* Since n==1 was handled, now n >= 2 */
    /* Reload n, a, out since we may have fallen through */
    movq %rdi, %r14
    movq %rsi, %r12
    movq %rdx, %r13

    /* Set up loop: process elements one at a time */
    /* rax = running sum */
    movq (%r12), %rax
    movq %rax, (%r13)
    leaq 8(%r12), %r12
    leaq 8(%r13), %r13
    decq %r14

.Lloop:
    jz .Lend

    /* Load next element */
    movq (%r12), %rbx
    addq %rax, %rbx
    movq %rbx, %rax        /* update running sum */
    movq %rax, (%r13)      /* store to output */

    leaq 8(%r12), %r12
    leaq 8(%r13), %r13
    decq %r14
    jmp .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.size prefix_sum, .-prefix_sum
