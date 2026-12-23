/* prefix_sum.S - x86-64 implementation of prefix_sum using unrolled scalar loop */
/* GNU assembler, AT&T syntax, System V ABI */

.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Parameters:
       rdi = n (number of elements)
       rsi = a (input array)
       rdx = out (output array)
    */

    /* Register usage:
       r8  = running sum (accumulator)
       rax, rcx, r9, r10 = temporaries for loading 4 elements
       rdi, rsi, rdx are modified as loop counters/pointers
    */

    xorq    %r8, %r8            /* running sum = 0 */

    /* Main loop: process 4 elements per iteration */
.Lloop4:
    cmpq    $4, %rdi
    jl      .Lloop1             /* fewer than 4 elements left */

    /* Load 4 elements from a */
    movq    (%rsi), %rax        /* a0 */
    movq    8(%rsi), %rcx       /* a1 */
    movq    16(%rsi), %r9       /* a2 */
    movq    24(%rsi), %r10      /* a3 */

    /* Inclusive prefix sum within the chunk */
    addq    %rax, %rcx          /* a0+a1 */
    addq    %rcx, %r9           /* a0+a1+a2 */
    addq    %r9, %r10           /* a0+a1+a2+a3 */

    /* Add running sum from previous chunks */
    addq    %r8, %rax
    addq    %r8, %rcx
    addq    %r8, %r9
    addq    %r8, %r10

    /* Store results to out */
    movq    %rax, (%rdx)
    movq    %rcx, 8(%rdx)
    movq    %r9, 16(%rdx)
    movq    %r10, 24(%rdx)

    /* Update running sum to the last prefix sum of this chunk */
    movq    %r10, %r8

    /* Advance pointers and decrement count */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lloop4

/* Tail loop: process remaining 1-3 elements */
.Lloop1:
    testq   %rdi, %rdi
    jz      .Ldone

    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r8

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lloop1

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
