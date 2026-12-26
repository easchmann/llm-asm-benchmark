/* sort8: sort each consecutive group of 8 longs in place, ascending.
 *
 * void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Strategy: scalar Batcher odd-even mergesort network on 8 elements
 * (19 compare-exchanges, 6 layers) using 8 general-purpose registers and
 * cmov pairs.  Branch-free, no calls, no stack spills beyond saving
 * callee-saved registers once.
 *
 * Network (Batcher odd-even merge sort, 8 inputs):
 *   L1: (0,1)(2,3)(4,5)(6,7)
 *   L2: (0,2)(1,3)(4,6)(5,7)
 *   L3: (1,2)(5,6)
 *   L4: (0,4)(1,5)(2,6)(3,7)
 *   L5: (2,4)(3,5)
 *   L6: (1,2)(3,4)(5,6)
 *
 * Register map for the 8 slots:
 *   slot0=%rax  slot1=%rcx  slot2=%rdx  slot3=%r8
 *   slot4=%r9   slot5=%r10  slot6=%r11  slot7=%rbx
 * Scratch: %r12 (min), %r13 (max).
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* CX lo, hi : compare-exchange so that lo <= hi afterwards.
 *   t_min = min(lo,hi), t_max = max(lo,hi)
 * Implemented with cmp + two cmovs into scratch, then move back.
 */
.macro CX lo, hi
    movq    \lo, %r12
    movq    \hi, %r13
    cmpq    %r13, %r12          /* compare lo with hi */
    cmovgq  %r13, \lo           /* lo = (lo > hi) ? hi : lo  = min */
    cmovgq  %r12, \hi           /* hi = (lo > hi) ? lo : hi  = max */
.endm

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    shrq    $3, %rdi                /* number of groups = n/8 */
    jz      .Ldone

    .p2align 4
.Lgroup:
    movq    0(%rsi),  %rax          /* slot0 */
    movq    8(%rsi),  %rcx          /* slot1 */
    movq    16(%rsi), %rdx          /* slot2 */
    movq    24(%rsi), %r8           /* slot3 */
    movq    32(%rsi), %r9           /* slot4 */
    movq    40(%rsi), %r10          /* slot5 */
    movq    48(%rsi), %r11          /* slot6 */
    movq    56(%rsi), %rbx          /* slot7 */

    /* ---- L1: (0,1)(2,3)(4,5)(6,7) ---- */
    CX      %rax, %rcx
    CX      %rdx, %r8
    CX      %r9,  %r10
    CX      %r11, %rbx

    /* ---- L2: (0,2)(1,3)(4,6)(5,7) ---- */
    CX      %rax, %rdx
    CX      %rcx, %r8
    CX      %r9,  %r11
    CX      %r10, %rbx

    /* ---- L3: (1,2)(5,6) ---- */
    CX      %rcx, %rdx
    CX      %r10, %r11

    /* ---- L4: (0,4)(1,5)(2,6)(3,7) ---- */
    CX      %rax, %r9
    CX      %rcx, %r10
    CX      %rdx, %r11
    CX      %r8,  %rbx

    /* ---- L5: (2,4)(3,5) ---- */
    CX      %rdx, %r9
    CX      %r8,  %r10

    /* ---- L6: (1,2)(3,4)(5,6) ---- */
    CX      %rcx, %rdx
    CX      %r8,  %r9
    CX      %r10, %r11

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
    jnz     .Lgroup

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
