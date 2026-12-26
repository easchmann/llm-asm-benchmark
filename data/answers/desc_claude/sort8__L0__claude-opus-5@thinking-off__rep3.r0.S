    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8)
 *   rsi = a
 *
 * Sorts each consecutive block of 8 longs in place using the
 * given 19-comparator sorting network.
 */
sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdx = byte count = n*8 ; loop over blocks of 64 bytes */
    leaq    (,%rdi,8), %rdx
    xorl    %ecx, %ecx              /* byte offset */

.Lloop:
    /* v0..v7 */
    movq    0(%rsi,%rcx), %r8       /* v0 */
    movq    8(%rsi,%rcx), %r9       /* v1 */
    movq   16(%rsi,%rcx), %r10      /* v2 */
    movq   24(%rsi,%rcx), %r11      /* v3 */
    movq   32(%rsi,%rcx), %r12      /* v4 */
    movq   40(%rsi,%rcx), %r13      /* v5 */
    movq   48(%rsi,%rcx), %r14      /* v6 */
    movq   56(%rsi,%rcx), %r15      /* v7 */

/* CMPEX(x, y): if x > y swap.  min -> x, max -> y
 * uses rax (min) and rbx (max) as scratch.
 */
#define CMPEX(x, y)        \
    movq    x, %rax;       \
    movq    y, %rbx;       \
    cmpq    %rbx, %rax;    \
    cmovg   %rbx, x;       \
    cmovg   %rax, y

    /* layer 1 */
    CMPEX(%r8,  %r9)        /* {0,1} */
    CMPEX(%r10, %r11)       /* {2,3} */
    CMPEX(%r12, %r13)       /* {4,5} */
    CMPEX(%r14, %r15)       /* {6,7} */

    /* layer 2 */
    CMPEX(%r8,  %r10)       /* {0,2} */
    CMPEX(%r9,  %r11)       /* {1,3} */
    CMPEX(%r12, %r14)       /* {4,6} */
    CMPEX(%r13, %r15)       /* {5,7} */

    /* layer 3 */
    CMPEX(%r9,  %r10)       /* {1,2} */
    CMPEX(%r13, %r14)       /* {5,6} */

    /* layer 4 */
    CMPEX(%r8,  %r12)       /* {0,4} */
    CMPEX(%r11, %r15)       /* {3,7} */

    /* layer 5 */
    CMPEX(%r9,  %r13)       /* {1,5} */
    CMPEX(%r10, %r14)       /* {2,6} */

    /* layer 6 */
    CMPEX(%r9,  %r12)       /* {1,4} */
    CMPEX(%r11, %r14)       /* {3,6} */

    /* layer 7 */
    CMPEX(%r10, %r12)       /* {2,4} */
    CMPEX(%r11, %r13)       /* {3,5} */

    /* layer 8 */
    CMPEX(%r11, %r12)       /* {3,4} */

#undef CMPEX

    movq    %r8,   0(%rsi,%rcx)
    movq    %r9,   8(%rsi,%rcx)
    movq    %r10, 16(%rsi,%rcx)
    movq    %r11, 24(%rsi,%rcx)
    movq    %r12, 32(%rsi,%rcx)
    movq    %r13, 40(%rsi,%rcx)
    movq    %r14, 48(%rsi,%rcx)
    movq    %r15, 56(%rsi,%rcx)

    addq    $64, %rcx
    cmpq    %rdx, %rcx
    jb      .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
