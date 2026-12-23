/* histogram: counts occurrences of each value in data and stores in hist */
.globl histogram
histogram:
    /* Save callee-saved registers we will use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Parameters:
     *  %rdi = n
     *  %rsi = data
     *  %rdx = nbins
     *  %rcx = hist
     */
    movq  %rdi, %r12      /* n */
    movq  %rsi, %r13      /* data */
    movq  %rdx, %r14      /* nbins */
    movq  %rcx, %r15      /* hist */

    /* Zero out the histogram array */
    movq  %r14, %rcx      /* count = nbins */
    movq  %r15, %rdi      /* destination = hist */
    xorl  %eax, %eax      /* fill value = 0 */
    rep stosq             /* hist[i] = 0 for i = 0 .. nbins-1 */

    /* Prepare pointers for the counting loop */
    leaq  (%r13,%r12,8), %rdi   /* end = data + n*8 */
    movq  %r13, %rbx            /* cur = data */

    /* If there are fewer than 4 elements, skip the unrolled loop */
    cmpq  $4, %r12
    jb    .Lremainder

    /* Main unrolled loop: process 4 elements at a time */
    leaq  -32(%rdi), %rsi       /* limit = end - 32 */
.Lunroll4:
    movq  0(%rbx), %rax
    incq  (%r15,%rax,8)
    movq  8(%rbx), %rax
    incq  (%r15,%rax,8)
    movq  16(%rbx), %rax
    incq  (%r15,%rax,8)
    movq  24(%rbx), %rax
    incq  (%r15,%rax,8)

    addq  $32, %rbx
    cmpq  %rsi, %rbx
    jbe   .Lunroll4

.Lremainder:
    /* Handle remaining 0..3 elements */
    cmpq  %rdi, %rbx
    jae   .Ldone
.Lrem_loop:
    movq  (%rbx), %rax
    incq  (%r15,%rax,8)
    addq  $8, %rbx
    cmpq  %rdi, %rbx
    jb    .Lrem_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
