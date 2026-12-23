/*
 * void sort8(long n, long *a)
 *
 * Sorts each block of 8 consecutive longs in place using the fixed
 * 19-comparator sorting network given by NET.  n is a positive multiple
 * of 8.  Fully branchless comparators (cmp + 2 x cmovg).
 *
 * System V ABI: rdi = n, rsi = a.
 *
 * Register map inside the block loop:
 *   v[0]=rax  v[1]=rcx  v[2]=rdx  v[3]=rdi
 *   v[4]=r8   v[5]=r9   v[6]=r10  v[7]=r11
 *   rsi = current block pointer, rbp = end pointer (a + 8*n bytes),
 *   rbx = swap temporary.
 */
    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    pushq   %rbp
    pushq   %rbx
    leaq    (%rsi,%rdi,8), %rbp     # end = a + n elements (8*n bytes)
    cmpq    %rbp, %rsi              # defensive: nothing to do if a >= end
    jae     .Ldone

    .p2align 4
.Lloop:
    /* load the 8-element block */
    movq    0(%rsi),  %rax          # v0
    movq    8(%rsi),  %rcx          # v1
    movq    16(%rsi), %rdx          # v2
    movq    24(%rsi), %rdi          # v3
    movq    32(%rsi), %r8           # v4
    movq    40(%rsi), %r9           # v5
    movq    48(%rsi), %r10          # v6
    movq    56(%rsi), %r11          # v7

    /* comparator (lo,hi): save lo, cmp sets lo-hi, cmovg swaps if lo>hi */

    /* 1: (0,1) */
    movq    %rax, %rbx
    cmpq    %rcx, %rax
    cmovgq  %rcx, %rax
    cmovgq  %rbx, %rcx

    /* 2: (2,3) */
    movq    %rdx, %rbx
    cmpq    %rdi, %rdx
    cmovgq  %rdi, %rdx
    cmovgq  %rbx, %rdi

    /* 3: (4,5) */
    movq    %r8, %rbx
    cmpq    %r9, %r8
    cmovgq  %r9, %r8
    cmovgq  %rbx, %r9

    /* 4: (6,7) */
    movq    %r10, %rbx
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovgq  %rbx, %r11

    /* 5: (0,2) */
    movq    %rax, %rbx
    cmpq    %rdx, %rax
    cmovgq  %rdx, %rax
    cmovgq  %rbx, %rdx

    /* 6: (1,3) */
    movq    %rcx, %rbx
    cmpq    %rdi, %rcx
    cmovgq  %rdi, %rcx
    cmovgq  %rbx, %rdi

    /* 7: (4,6) */
    movq    %r8, %rbx
    cmpq    %r10, %r8
    cmovgq  %r10, %r8
    cmovgq  %rbx, %r10

    /* 8: (5,7) */
    movq    %r9, %rbx
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovgq  %rbx, %r11

    /* 9: (1,2) */
    movq    %rcx, %rbx
    cmpq    %rdx, %rcx
    cmovgq  %rdx, %rcx
    cmovgq  %rbx, %rdx

    /* 10: (5,6) */
    movq    %r9, %rbx
    cmpq    %r10, %r9
    cmovgq  %r10, %r9
    cmovgq  %rbx, %r10

    /* 11: (0,4) */
    movq    %rax, %rbx
    cmpq    %r8, %rax
    cmovgq  %r8, %rax
    cmovgq  %rbx, %r8

    /* 12: (3,7) */
    movq    %rdi, %rbx
    cmpq    %r11, %rdi
    cmovgq  %r11, %rdi
    cmovgq  %rbx, %r11

    /* 13: (1,5) */
    movq    %rcx, %rbx
    cmpq    %r9, %rcx
    cmovgq  %r9, %rcx
    cmovgq  %rbx, %r9

    /* 14: (2,6) */
    movq    %rdx, %rbx
    cmpq    %r10, %rdx
    cmovgq  %r10, %rdx
    cmovgq  %rbx, %r10

    /* 15: (1,4) */
    movq    %rcx, %rbx
    cmpq    %r8, %rcx
    cmovgq  %r8, %rcx
    cmovgq  %rbx, %r8

    /* 16: (3,6) */
    movq    %rdi, %rbx
    cmpq    %r10, %rdi
    cmovgq  %r10, %rdi
    cmovgq  %rbx, %r10

    /* 17: (2,4) */
    movq    %rdx, %rbx
    cmpq    %r8, %rdx
    cmovgq  %r8, %rdx
    cmovgq  %rbx, %r8

    /* 18: (3,5) */
    movq    %rdi, %rbx
    cmpq    %r9, %rdi
    cmovgq  %r9, %rdi
    cmovgq  %rbx, %r9

    /* 19: (3,4) */
    movq    %rdi, %rbx
    cmpq    %r8, %rdi
    cmovgq  %r8, %rdi
    cmovgq  %rbx, %r8

    /* store the sorted block back */
    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %rdi, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    addq    $64, %rsi               # next block of 8 longs
    cmpq    %rbp, %rsi
    jb      .Lloop

.Ldone:
    popq    %rbx
    popq    %rbp
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
