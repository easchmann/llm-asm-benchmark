/*
 * sort8.S - Sort groups of 8 long integers in place using a sorting network.
 *           System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * void sort8(long n, long *a);
 *   n: number of elements (positive multiple of 8)
 *   a: array of n long (64-bit signed) integers, sorted in place.
 */

.code64
.section .text
.global sort8
.type sort8, @function

sort8:
    /* Prologue: save callee-saved rbx (used as 8th element register) */
    push    %rbx

    /* Allocate 8 bytes on stack for a temporary used in compare-exchange */
    sub     $8, %rsp

    /* Arguments:
     *   rdi = n (number of elements)
     *   rsi = a (pointer to array)
     * We need n/8 iterations. Each iteration processes 8 elements (64 bytes).
     */
    mov     %rdi, %rax            # rax = n
    shr     $3, %rax              # rax = n / 8 (number of groups)
    test    %rax, %rax
    jz      .Ldone                # if n==0, nothing to do (though n is positive multiple of 8)

    /* Use caller-saved registers for the 8 elements:
     *   rax, rcx, rdx, r8, r9, r10, r11, rbx
     * rbx is callee-saved but we saved it above.
     * rdi will hold the loop counter (n/8).
     * rsi is the base pointer, updated each iteration.
     */
    mov     %rax, %rdi            # rdi = loop counter

.Lloop:
    /* Load 8 elements from memory into registers */
    mov     (%rsi), %rax          # a[0]
    mov     8(%rsi), %rcx         # a[1]
    mov     16(%rsi), %rdx        # a[2]
    mov     24(%rsi), %r8         # a[3]
    mov     32(%rsi), %r9         # a[4]
    mov     40(%rsi), %r10        # a[5]
    mov     48(%rsi), %r11        # a[6]
    mov     56(%rsi), %rbx        # a[7]

    /* Sorting network for 8 elements (Batcher's odd-even mergesort).
     * Each compare-exchange uses the stack temporary at (%rsp).
     * Macro-like sequence:
     *   mov %lo, (%rsp)
     *   cmp %lo, %hi
     *   cmovg %hi, %lo
     *   cmovg (%rsp), %hi
     */

    /* Stage 1: (0,1), (2,3), (4,5), (6,7) */
    /* (0,1): rax, rcx */
    mov     %rax, (%rsp)
    cmp     %rax, %rcx
    cmovg   %rcx, %rax
    cmovg   (%rsp), %rcx
    /* (2,3): rdx, r8 */
    mov     %rdx, (%rsp)
    cmp     %rdx, %r8
    cmovg   %r8, %rdx
    cmovg   (%rsp), %r8
    /* (4,5): r9, r10 */
    mov     %r9, (%rsp)
    cmp     %r9, %r10
    cmovg   %r10, %r9
    cmovg   (%rsp), %r10
    /* (6,7): r11, rbx */
    mov     %r11, (%rsp)
    cmp     %r11, %rbx
    cmovg   %rbx, %r11
    cmovg   (%rsp), %rbx

    /* Stage 2: (0,2), (1,3), (4,6), (5,7) */
    /* (0,2): rax, rdx */
    mov     %rax, (%rsp)
    cmp     %rax, %rdx
    cmovg   %rdx, %rax
    cmovg   (%rsp), %rdx
    /* (1,3): rcx, r8 */
    mov     %rcx, (%rsp)
    cmp     %rcx, %r8
    cmovg   %r8, %rcx
    cmovg   (%rsp), %r8
    /* (4,6): r9, r11 */
    mov     %r9, (%rsp)
    cmp     %r9, %r11
    cmovg   %r11, %r9
    cmovg   (%rsp), %r11
    /* (5,7): r10, rbx */
    mov     %r10, (%rsp)
    cmp     %r10, %rbx
    cmovg   %rbx, %r10
    cmovg   (%rsp), %rbx

    /* Stage 3: (1,2), (5,6) */
    /* (1,2): rcx, rdx */
    mov     %rcx, (%rsp)
    cmp     %rcx, %rdx
    cmovg   %rdx, %rcx
    cmovg   (%rsp), %rdx
    /* (5,6): r10, r11 */
    mov     %r10, (%rsp)
    cmp     %r10, %r11
    cmovg   %r11, %r10
    cmovg   (%rsp), %r11

    /* Stage 4: (0,4), (1,5), (2,6), (3,7) */
    /* (0,4): rax, r9 */
    mov     %rax, (%rsp)
    cmp     %rax, %r9
    cmovg   %r9, %rax
    cmovg   (%rsp), %r9
    /* (1,5): rcx, r10 */
    mov     %rcx, (%rsp)
    cmp     %rcx, %r10
    cmovg   %r10, %rcx
    cmovg   (%rsp), %r10
    /* (2,6): rdx, r11 */
    mov     %rdx, (%rsp)
    cmp     %rdx, %r11
    cmovg   %r11, %rdx
    cmovg   (%rsp), %r11
    /* (3,7): r8, rbx */
    mov     %r8, (%rsp)
    cmp     %r8, %rbx
    cmovg   %rbx, %r8
    cmovg   (%rsp), %rbx

    /* Stage 5: (2,4), (3,5) */
    /* (2,4): rdx, r9 */
    mov     %rdx, (%rsp)
    cmp     %rdx, %r9
    cmovg   %r9, %rdx
    cmovg   (%rsp), %r9
    /* (3,5): r8, r10 */
    mov     %r8, (%rsp)
    cmp     %r8, %r10
    cmovg   %r10, %r8
    cmovg   (%rsp), %r10

    /* Stage 6: (1,2), (3,4), (5,6) */
    /* (1,2): rcx, rdx */
    mov     %rcx, (%rsp)
    cmp     %rcx, %rdx
    cmovg   %rdx, %rcx
    cmovg   (%rsp), %rdx
    /* (3,4): r8, r9 */
    mov     %r8, (%rsp)
    cmp     %r8, %r9
    cmovg   %r9, %r8
    cmovg   (%rsp), %r9
    /* (5,6): r10, r11 */
    mov     %r10, (%rsp)
    cmp     %r10, %r11
    cmovg   %r11, %r10
    cmovg   (%rsp), %r11

    /* Stage 7: (2,3), (4,5) */
    /* (2,3): rdx, r8 */
    mov     %rdx, (%rsp)
    cmp     %rdx, %r8
    cmovg   %r8, %rdx
    cmovg   (%rsp), %r8
    /* (4,5): r9, r10 */
    mov     %r9, (%rsp)
    cmp     %r9, %r10
    cmovg   %r10, %r9
    cmovg   (%rsp), %r10

    /* Stage 8: (3,4) */
    /* (3,4): r8, r9 */
    mov     %r8, (%rsp)
    cmp     %r8, %r9
    cmovg   %r9, %r8
    cmovg   (%rsp), %r9

    /* Store sorted 8 elements back to memory */
    mov     %rax, (%rsi)
    mov     %rcx, 8(%rsi)
    mov     %rdx, 16(%rsi)
    mov     %r8, 24(%rsi)
    mov     %r9, 32(%rsi)
    mov     %r10, 40(%rsi)
    mov     %r11, 48(%rsi)
    mov     %rbx, 56(%rsi)

    /* Advance to next group */
    add     $64, %rsi
    dec     %rdi
    jnz     .Lloop

.Ldone:
    /* Epilogue */
    add     $8, %rsp
    pop     %rbx
    ret

.size sort8, .-sort8
