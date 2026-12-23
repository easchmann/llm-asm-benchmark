    .text
    .globl sort8
    .type sort8, @function

    .macro CE i, j
    movq    8*\i(%rsi), %rax
    movq    8*\j(%rsi), %rcx
    movq    %rax, %rdx
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %rdx, %rcx
    movq    %rax, 8*\i(%rsi)
    movq    %rcx, 8*\j(%rsi)
    .endm

sort8:
    testq   %rdi, %rdi
    jle     2f
    leaq    (%rsi,%rdi,8), %rdi
1:
    CE 0,1
    CE 2,3
    CE 4,5
    CE 6,7
    CE 0,2
    CE 1,3
    CE 4,6
    CE 5,7
    CE 1,2
    CE 5,6
    CE 0,4
    CE 3,7
    CE 1,5
    CE 2,6
    CE 1,4
    CE 3,6
    CE 2,4
    CE 3,5
    CE 3,4
    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jb      1b
2:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
