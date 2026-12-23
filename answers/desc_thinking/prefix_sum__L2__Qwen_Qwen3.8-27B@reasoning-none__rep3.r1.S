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

    movq %rdi, %r14    /* r14 = n */
    movq %rsi, %r12    /* r12 = a (input pointer) */
    movq %rdx, %r13    /* r13 = out (output pointer) */

    /* Check if n == 0 (though spec says n >= 1, handle gracefully) */
    cmpq $0, %r14
    je .Lend

    /* Initialize running sum */
    movq (%r12), %rax
    movq %rax, (%r13)

    /* Advance pointers */
    leaq 8(%r12), %r12
    leaq 8(%r13), %r13
    decq %r14

.Lloop:
    jz .Lend

    /* Load next element, add to running sum, store */
    movq (%r12), %rbx
    addq %rax, %rbx
    movq %rbx, %rax
    movq %rax, (%r13)

    leaq 8(%r12), %r12
    leaq 8(%r13), %r13
    decq %r14
    jmp .Lloop

.Lend:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.size prefix_sum, .-prefix_sum
