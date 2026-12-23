    .text
    .globl sort8
    .type sort8, @function

.macro CE i, j
    movq    (\i*8)(%rsi), %rax
    movq    (\j*8)(%rsi), %rcx
    movq    %rax, %rdx
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %rdx, %rcx
    movq    %rax, (\i*8)(%rsi)
    movq    %rcx, (\j*8)(%rsi)
.endm

sort8:
    testq   %rdi, %rdi
    jle     2f
1:
    CE 0,2
    CE 1,3
    CE 4,6
    CE 5,7
    CE 0,4
    CE 1,5
    CE 2,6
    CE 3,7
    CE 0,1
    CE 2,3
    CE 4,5
    CE 6,7
    CE 2,4
    CE 3,5
    CE 1,4
    CE 3,6
    CE 1,2
    CE 3,4
    CE 5,6
    addq    $64, %rsi
    subq    $8, %rdi
    jg      1b
2:
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
