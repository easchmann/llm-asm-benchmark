    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8)
 *   rsi = a
 *
 * Applies a 19-comparator sorting network to each block of 8 longs.
 * Comparators (indices into the block):
 *   (0,1) (2,3) (4,5) (6,7)
 *   (0,2) (1,3) (4,6) (5,7)
 *   (1,2) (5,6)
 *   (0,4) (3,7)
 *   (1,5) (2,6)
 *   (1,4) (3,6)
 *   (2,4) (3,5)
 *   (3,4)
 */

sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    /* We will keep the 8 elements of the block in registers:
     *   v0..v7 -> rax, rcx, rdx, r8, r9, r10, r11, rsi(no) ...
     * Use: rax rcx rdx r8 r9 r10 r11 and one callee-saved reg.
     */
    pushq   %rbx
    pushq   %rbp

    /* loop counter: number of blocks = n/8 */
    shrq    $3, %rdi            /* rdi = n/8 (n is a positive multiple of 8) */

.Lblock:
    movq    0(%rsi),  %rax      /* v0 */
    movq    8(%rsi),  %rcx      /* v1 */
    movq    16(%rsi), %rdx      /* v2 */
    movq    24(%rsi), %r8       /* v3 */
    movq    32(%rsi), %r9       /* v4 */
    movq    40(%rsi), %r10      /* v5 */
    movq    48(%rsi), %r11      /* v6 */
    movq    56(%rsi), %rbx      /* v7 */

/* macro-free compare-exchange: min->first, max->second
 * uses rbp as scratch
 */

    /* ---- layer 1 ---- */
    /* (0,1): rax,rcx */
    cmpq    %rcx, %rax
    movq    %rax, %rbp
    cmovg   %rcx, %rax
    cmovg   %rbp, %rcx

    /* (2,3): rdx,r8 */
    cmpq    %r8, %rdx
    movq    %rdx, %rbp
    cmovg   %r8, %rdx
    cmovg   %rbp, %r8

    /* (4,5): r9,r10 */
    cmpq    %r10, %r9
    movq    %r9, %rbp
    cmovg   %r10, %r9
    cmovg   %rbp, %r10

    /* (6,7): r11,rbx */
    cmpq    %rbx, %r11
    movq    %r11, %rbp
    cmovg   %rbx, %r11
    cmovg   %rbp, %rbx

    /* ---- layer 2 ---- */
    /* (0,2): rax,rdx */
    cmpq    %rdx, %rax
    movq    %rax, %rbp
    cmovg   %rdx, %rax
    cmovg   %rbp, %rdx

    /* (1,3): rcx,r8 */
    cmpq    %r8, %rcx
    movq    %rcx, %rbp
    cmovg   %r8, %rcx
    cmovg   %rbp, %r8

    /* (4,6): r9,r11 */
    cmpq    %r11, %r9
    movq    %r9, %rbp
    cmovg   %r11, %r9
    cmovg   %rbp, %r11

    /* (5,7): r10,rbx */
    cmpq    %rbx, %r10
    movq    %r10, %rbp
    cmovg   %rbx, %r10
    cmovg   %rbp, %rbx

    /* ---- layer 3 ---- */
    /* (1,2): rcx,rdx */
    cmpq    %rdx, %rcx
    movq    %rcx, %rbp
    cmovg   %rdx, %rcx
    cmovg   %rbp, %rdx

    /* (5,6): r10,r11 */
    cmpq    %r11, %r10
    movq    %r10, %rbp
    cmovg   %r11, %r10
    cmovg   %rbp, %r11

    /* ---- layer 4 ---- */
    /* (0,4): rax,r9 */
    cmpq    %r9, %rax
    movq    %rax, %rbp
    cmovg   %r9, %rax
    cmovg   %rbp, %r9

    /* (3,7): r8,rbx */
    cmpq    %rbx, %r8
    movq    %r8, %rbp
    cmovg   %rbx, %r8
    cmovg   %rbp, %rbx

    /* ---- layer 5 ---- */
    /* (1,5): rcx,r10 */
    cmpq    %r10, %rcx
    movq    %rcx, %rbp
    cmovg   %r10, %rcx
    cmovg   %rbp, %r10

    /* (2,6): rdx,r11 */
    cmpq    %r11, %rdx
    movq    %rdx, %rbp
    cmovg   %r11, %rdx
    cmovg   %rbp, %r11

    /* ---- layer 6 ---- */
    /* (1,4): rcx,r9 */
    cmpq    %r9, %rcx
    movq    %rcx, %rbp
    cmovg   %r9, %rcx
    cmovg   %rbp, %r9

    /* (3,6): r8,r11 */
    cmpq    %r11, %r8
    movq    %r8, %rbp
    cmovg   %r11, %r8
    cmovg   %rbp, %r11

    /* ---- layer 7 ---- */
    /* (2,4): rdx,r9 */
    cmpq    %r9, %rdx
    movq    %rdx, %rbp
    cmovg   %r9, %rdx
    cmovg   %rbp, %r9

    /* (3,5): r8,r10 */
    cmpq    %r10, %r8
    movq    %r8, %rbp
    cmovg   %r10, %r8
    cmovg   %rbp, %r10

    /* ---- layer 8 ---- */
    /* (3,4): r8,r9 */
    cmpq    %r9, %r8
    movq    %r8, %rbp
    cmovg   %r9, %r8
    cmovg   %rbp, %r9

    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jne     .Lblock

    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
