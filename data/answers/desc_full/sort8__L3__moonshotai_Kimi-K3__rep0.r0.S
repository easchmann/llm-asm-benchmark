/* sort8: sort each consecutive group of 8 longs in ascending order (in place)
 *
 * void sort8(long n, long *a)
 *   rdi = n  (positive multiple of 8)
 *   rsi = a
 *
 * Uses a branchless 19-comparator Batcher odd-even mergesort network
 * for 8 elements, applied to each group. Only caller-saved registers
 * (plus saved rbx/r12) are used; no function calls.
 */
    .text
    .globl sort8
    .type  sort8, @function

/* compare-exchange: after this, \a = min(\a,\b), \b = max(\a,\b) (signed) */
.macro CE a, b
    mov   \a, %r12
    cmp   \b, \a          /* flags = \a - \b */
    cmovg \b, \a          /* if \a > \b: \a = \b (min) */
    cmovg %r12, \b        /* if \a > \b: \b = old \a (max) */
.endm

sort8:
    push  %rbx
    push  %r12
    lea   (%rsi,%rdi,8), %rdi     /* rdi = end pointer = a + n */

.Lloop:
    cmp   %rdi, %rsi
    jae   .Ldone

    /* load one group of 8 */
    mov    0(%rsi), %rax
    mov    8(%rsi), %rcx
    mov   16(%rsi), %rdx
    mov   24(%rsi), %rbx
    mov   32(%rsi), %r8
    mov   40(%rsi), %r9
    mov   48(%rsi), %r10
    mov   56(%rsi), %r11

    /* Batcher odd-even mergesort network for 8 inputs (19 comparators) */
    CE %rax, %rcx     /* (0,1) */
    CE %rdx, %rbx     /* (2,3) */
    CE %r8,  %r9      /* (4,5) */
    CE %r10, %r11     /* (6,7) */
    CE %rax, %rdx     /* (0,2) */
    CE %rcx, %rbx     /* (1,3) */
    CE %r8,  %r10     /* (4,6) */
    CE %r9,  %r11     /* (5,7) */
    CE %rcx, %rdx     /* (1,2) */
    CE %r9,  %r10     /* (5,6) */
    CE %rax, %r8      /* (0,4) */
    CE %rcx, %r9      /* (1,5) */
    CE %rdx, %r10     /* (2,6) */
    CE %rbx, %r11     /* (3,7) */
    CE %rdx, %r8      /* (2,4) */
    CE %rbx, %r9      /* (3,5) */
    CE %rcx, %rdx     /* (1,2) */
    CE %rbx, %r8      /* (3,4) */
    CE %r9,  %r10     /* (5,6) */

    /* store sorted group */
    mov   %rax,  0(%rsi)
    mov   %rcx,  8(%rsi)
    mov   %rdx, 16(%rsi)
    mov   %rbx, 24(%rsi)
    mov   %r8,  32(%rsi)
    mov   %r9,  40(%rsi)
    mov   %r10, 48(%rsi)
    mov   %r11, 56(%rsi)

    add   $64, %rsi
    jmp   .Lloop

.Ldone:
    pop   %r12
    pop   %rbx
    ret
    .size sort8, .-sort8
