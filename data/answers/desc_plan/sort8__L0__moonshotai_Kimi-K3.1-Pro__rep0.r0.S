    .text

    /* Signed 64-bit compare/exchange using flags preserved by CMOV. */
    .macro CE lo, hi
    movq    \lo, %rax
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %rax, \hi
    .endm

    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    /* Defensively reject sizes outside the specified domain. */
    testq   %rdi, %rdi
    jle     .Lreturn
    testq   $7, %rdi
    jne     .Lreturn

    /* RDI = a + n, expressed as the one-past-the-end byte address. */
    leaq    (%rsi,%rdi,8), %rdi

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

.Lgroup:
    movq     0(%rsi), %r8       /* v[0] */
    movq     8(%rsi), %r9       /* v[1] */
    movq    16(%rsi), %r10      /* v[2] */
    movq    24(%rsi), %r11      /* v[3] */
    movq    32(%rsi), %rbx      /* v[4] */
    movq    40(%rsi), %rbp      /* v[5] */
    movq    48(%rsi), %r12      /* v[6] */
    movq    56(%rsi), %r13      /* v[7] */

    CE      %r8,  %r9           /*  0: (0, 1) */
    CE      %r10, %r11          /*  1: (2, 3) */
    CE      %rbx, %rbp          /*  2: (4, 5) */
    CE      %r12, %r13          /*  3: (6, 7) */
    CE      %r8,  %r10          /*  4: (0, 2) */
    CE      %r9,  %r11          /*  5: (1, 3) */
    CE      %rbx, %r12          /*  6: (4, 6) */
    CE      %rbp, %r13          /*  7: (5, 7) */
    CE      %r9,  %r10          /*  8: (1, 2) */
    CE      %rbp, %r12          /*  9: (5, 6) */
    CE      %r8,  %rbx          /* 10: (0, 4) */
    CE      %r11, %r13          /* 11: (3, 7) */
    CE      %r9,  %rbp          /* 12: (1, 5) */
    CE      %r10, %r12          /* 13: (2, 6) */
    CE      %r9,  %rbx          /* 14: (1, 4) */
    CE      %r11, %r12          /* 15: (3, 6) */
    CE      %r10, %rbx          /* 16: (2, 4) */
    CE      %r11, %rbp          /* 17: (3, 5) */
    CE      %r11, %rbx          /* 18: (3, 4) */

    movq    %r8,   0(%rsi)
    movq    %r9,   8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %rbx, 32(%rsi)
    movq    %rbp, 40(%rsi)
    movq    %r12, 48(%rsi)
    movq    %r13, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jne     .Lgroup

    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Lreturn:
    ret

    .purgem CE
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
