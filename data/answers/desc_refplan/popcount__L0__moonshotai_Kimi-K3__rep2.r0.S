/* popcount(long n, const unsigned long *a, long *counts)
 *
 * System V calling convention:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Register use:
 *   rdi  remaining element count (decremented)
 *   rsi  input pointer (advanced by 8)
 *   rdx  output pointer (advanced by 8)
 *   rax  current value v / result
 *   rcx  temporary
 *   r8   0x5555555555555555
 *   r9   0x3333333333333333
 *   r10  0x0F0F0F0F0F0F0F0F
 *   r11  0x0101010101010101
 *
 * Uses only caller-saved registers; no stack usage.
 */

    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    mov (%rsi), %rax            /* v = a[i] */

    /* v = v - ((v >> 1) & 0x5555555555555555) */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333) */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* v = (v * 0x0101010101010101) >> 56  (top byte = total count) */
    imul %r11, %rax
    shr $56, %rax

    mov %rax, (%rdx)            /* counts[i] = c */

    add $8, %rsi
    add $8, %rdx
    sub $1, %rdi
    jne .Lloop                  /* n >= 1, so do-while is safe */

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
