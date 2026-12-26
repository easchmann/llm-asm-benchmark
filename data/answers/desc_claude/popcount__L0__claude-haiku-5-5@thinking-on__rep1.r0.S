/* popcount.S
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Uses the SWAR (bit-parallel) Hamming weight algorithm with
 * base x86-64 instructions only. No external calls.
 */

    .section .rodata
    .align 8
.LM1:   .quad 0x5555555555555555      /* 0101... */
.LM2:   .quad 0x3333333333333333      /* 0011... */
.LM4:   .quad 0x0f0f0f0f0f0f0f0f      /* low nibble of each byte */
.LH01:  .quad 0x0101010101010101      /* sum bytes via multiply */

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    testq   %rdi, %rdi
    jle     2f                        /* n <= 0: nothing to do */
    xorl    %eax, %eax                /* i = 0 */

1:
    movq    (%rsi,%rax,8), %rcx       /* v = a[i] */

    /* step 1: count bits in each 2-bit field */
    movq    %rcx, %r8
    shrq    $1, %r8
    andq    .LM1(%rip), %r8
    subq    %r8, %rcx                 /* v -= (v >> 1) & 0x55... */

    /* step 2: count bits in each 4-bit field */
    movq    %rcx, %r8
    shrq    $2, %r8
    andq    .LM2(%rip), %r8
    andq    .LM2(%rip), %rcx
    addq    %r8, %rcx                 /* v = (v & 0x33..) + ((v >> 2) & 0x33..) */

    /* step 3: count bits in each byte */
    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    andq    .LM4(%rip), %rcx          /* each byte holds its bit count (<= 8) */

    /* step 4: sum all bytes into the top byte */
    imulq   .LH01(%rip), %rcx
    shrq    $56, %rcx

    movq    %rcx, (%rdx,%rax,8)       /* counts[i] = result */

    incq    %rax
    cmpq    %rdi, %rax
    jl      1b

2:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
