        .text
        .globl  sort8
        .type   sort8, @function

        .macro  CE x, y
        movq    \x, %r12
        cmpq    \y, \x
        cmovg   \y, \x
        cmovg   %r12, \y
        .endm

sort8:
        cmpq    $8, %rdi
        jl      .Lsort8_return

        shrq    $3, %rdi
        pushq   %rbx
        pushq   %r12

        .p2align 4
.Lsort8_loop:
        movq     0(%rsi), %rax
        movq     8(%rsi), %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %r8
        movq    32(%rsi), %r9
        movq    40(%rsi), %r10
        movq    48(%rsi), %r11
        movq    56(%rsi), %rbx

        CE      %rax, %rcx
        CE      %rdx, %r8
        CE      %r9, %r10
        CE      %r11, %rbx

        CE      %rax, %rdx
        CE      %rcx, %r8
        CE      %r9, %r11
        CE      %r10, %rbx

        CE      %rcx, %rdx
        CE      %r10, %r11
        CE      %rax, %r9
        CE      %r8, %rbx

        CE      %rcx, %r10
        CE      %rdx, %r11

        CE      %rcx, %r9
        CE      %r8, %r11

        CE      %rdx, %r9
        CE      %r8, %r10

        CE      %r8, %r9

        movq    %rax,   0(%rsi)
        movq    %rcx,   8(%rsi)
        movq    %rdx,  16(%rsi)
        movq    %r8,   24(%rsi)
        movq    %r9,   32(%rsi)
        movq    %r10,  40(%rsi)
        movq    %r11,  48(%rsi)
        movq    %rbx,  56(%rsi)

        addq    $64, %rsi
        decq    %rdi
        jnz     .Lsort8_loop

        popq    %r12
        popq    %rbx

.Lsort8_return:
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
