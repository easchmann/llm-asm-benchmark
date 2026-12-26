/* void sort8(long n, long *a)
 * Sorts each consecutive group of 8 signed 64-bit longs in place.
 * Uses a 19-comparator sorting network (Green/Knuth), branchless via cmov.
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* CE x, y : after this, x <= y (signed).  Uses %r11 as scratch.
 * cmp %y,%x sets flags for x - y.  If x > y: x <- y, y <- old x.   */
    .macro CE x, y
    mov   %\x, %r11
    cmp   %\y, %\x
    cmovg %\y, %\x
    cmovg %r11, %\y
    .endm

sort8:
    /* rdi = n, rsi = a.  Save callee-saved registers we use. */
    push  %rbx
    push  %r12

    mov   %rsi, %rbx                 /* rbx = current group pointer */
    mov   %rdi, %r12
    shl   $3, %r12                   /* r12 = n * 8 bytes */
    add   %rsi, %r12                 /* r12 = end pointer */

1:  cmp   %r12, %rbx
    jae   2f

    /* Load 8 elements into rax,rcx,rdx,rsi,rdi,r8,r9,r10 */
    mov   0(%rbx),  %rax
    mov   8(%rbx),  %rcx
    mov   16(%rbx), %rdx
    mov   24(%rbx), %rsi
    mov   32(%rbx), %rdi
    mov   40(%rbx), %r8
    mov   48(%rbx), %r9
    mov   56(%rbx), %r10

    /* 19-comparator sorting network, 6 layers */
    /* Layer 1 */
    CE    rax, rdx
    CE    rcx, rsi
    CE    rdi, r9
    CE    r8,  r10
    /* Layer 2 */
    CE    rax, rdi
    CE    rcx, r8
    CE    rdx, r9
    CE    rsi, r10
    /* Layer 3 */
    CE    rax, rcx
    CE    rdx, rsi
    CE    rdi, r8
    CE    r9,  r10
    /* Layer 4 */
    CE    rdx, rdi
    CE    rsi, r8
    /* Layer 5 */
    CE    rcx, rdi
    CE    rsi, r9
    /* Layer 6 */
    CE    rcx, rdx
    CE    rsi, rdi
    CE    r8,  r9

    /* Store back */
    mov   %rax, 0(%rbx)
    mov   %rcx, 8(%rbx)
    mov   %rdx, 16(%rbx)
    mov   %rsi, 24(%rbx)
    mov   %rdi, 32(%rbx)
    mov   %r8,  40(%rbx)
    mov   %r9,  48(%rbx)
    mov   %r10, 56(%rbx)

    add   $64, %rbx
    jmp   1b

2:  pop   %r12
    pop   %rbx
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
