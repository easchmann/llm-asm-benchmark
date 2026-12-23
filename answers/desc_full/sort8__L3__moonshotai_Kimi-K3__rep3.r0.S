    .text

    /* Compare-exchange: SORT_CE lo, hi ensures lo <= hi (signed). */
    .macro SORT_CE lo, hi
        cmpq    \hi, \lo
        movq    \lo, %rbp
        cmovg   \hi, \lo
        cmovg   %rbp, \hi
    .endm

    .p2align 4
    .globl  sort8
    .type   sort8, @function
sort8:
    pushq   %rbx
    pushq   %rbp

    testq   %rdi, %rdi
    jle     .Ldone

.Lnext_group:
    movq      0(%rsi), %r8
    movq      8(%rsi), %r9
    movq     16(%rsi), %r10
    movq     24(%rsi), %r11
    movq     32(%rsi), %rax
    movq     40(%rsi), %rcx
    movq     48(%rsi), %rdx
    movq     56(%rsi), %rbx

    /* Optimal 19-comparator sorting network for eight values. */

    SORT_CE %r8,  %r9
    SORT_CE %r10, %r11
    SORT_CE %rax, %rcx
    SORT_CE %rdx, %rbx

    SORT_CE %r8,  %r10
    SORT_CE %r9,  %r11
    SORT_CE %rax, %rdx
    SORT_CE %rcx, %rbx

    SORT_CE %r9,  %r10
    SORT_CE %rcx, %rdx

    SORT_CE %r8,  %rax
    SORT_CE %r9,  %rcx
    SORT_CE %r10, %rdx
    SORT_CE %r11, %rbx

    SORT_CE %r10, %rax
    SORT_CE %r11, %rcx

    SORT_CE %r9,  %r10
    SORT_CE %r11, %rax
    SORT_CE %rcx, %rdx

    movq    %r8,    0(%rsi)
    movq    %r9,    8(%rsi)
    movq    %r10,  16(%rsi)
    movq    %r11,  24(%rsi)
    movq    %rax,  32(%rsi)
    movq    %rcx,  40(%rsi)
    movq    %rdx,  48(%rsi)
    movq    %rbx,  56(%rsi)

    addq    $64, %rsi
    subq    $8, %rdi
    jnz     .Lnext_group

.Ldone:
    popq    %rbp
    popq    %rbx
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
