    .text
    .globl sort8
    .type sort8, @function

# Compare-exchange: afterwards \x <= \y (signed), temp is %r12.
# cmp sets flags from x - y. "g" means x > y. mov and cmov do not
# change flags, so both cmovg instructions use the same compare.
.macro CE x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
.endm

sort8:
    pushq   %rbx
    pushq   %r12
    leaq    (%rsi,%rdi,8), %rdi        # end pointer
    cmpq    %rdi, %rsi
    jae     .Ldone
.Lloop:
    movq    0(%rsi),  %rax
    movq    8(%rsi),  %rbx
    movq    16(%rsi), %rcx
    movq    24(%rsi), %rdx
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %r11

    # layer 1: (0,2),(1,3),(4,6),(5,7)
    CE %rax, %rcx
    CE %rbx, %rdx
    CE %r8,  %r10
    CE %r9,  %r11
    # layer 2: (0,4),(1,5),(2,6),(3,7)
    CE %rax, %r8
    CE %rbx, %r9
    CE %rcx, %r10
    CE %rdx, %r11
    # layer 3: (0,1),(2,3),(4,5),(6,7)
    CE %rax, %rbx
    CE %rcx, %rdx
    CE %r8,  %r9
    CE %r10, %r11
    # layer 4: (2,4),(3,5)
    CE %rcx, %r8
    CE %rdx, %r9
    # layer 5: (1,4),(3,6)
    CE %rbx, %r8
    CE %rdx, %r10
    # layer 6: (1,2),(3,4),(5,6)
    CE %rbx, %rcx
    CE %rdx, %r8
    CE %r9,  %r10

    movq    %rax, 0(%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jb      .Lloop
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
