.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constants into caller-saved registers */
    movabs $0x5555555555555555, %r8   /* 0101… mask */
    movabs $0x3333333333333333, %r9   /* 0011… mask */
    movabs $0x0F0F0F0F0F0F0F0F, %r10  /* 00001111… mask */
    movabs $0x0101010101010101, %r11  /* multiplier */

    /* n is in %rdi, a in %rsi, counts in %rdx */
    test %rdi, %rdi
    jz 1f                             /* n == 0 (not possible per spec, but safe) */

.Loop:
    /* Load 64-bit element */
    mov (%rsi), %rax

    /* Step 1: 2-bit counts */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: 4-bit counts */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    /* Step 3: 8-bit counts (per byte) */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: horizontal sum of bytes via multiply */
    imul %r11, %rax                   /* low 64 bits hold the sum in top byte */
    shr $56, %rax                     /* isolate total count (0..64) */

    /* Store result */
    mov %rax, (%rdx)

    /* Advance pointers and loop */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Loop

1:
    ret
.size popcount, .-popcount
