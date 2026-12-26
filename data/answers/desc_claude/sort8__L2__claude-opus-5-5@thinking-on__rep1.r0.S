    .text
    .globl  sort8
    .type   sort8, @function

# Compare-exchange: after it runs, \x = min(\x,\y) and \y = max(\x,\y) (signed)
    .macro CE x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovgq  \y, \x
    cmovgq  %r12, \y
    .endm

# void sort8(long n, long *a)
#   rdi = n, rsi = a
sort8:
    pushq   %rbx
    pushq   %r12
    leaq    (%rsi,%rdi,8), %rdi      # end pointer
    cmpq    %rdi, %rsi
    jae     .Ldone
    .p2align 4
.Lloop:
    movq    0(%rsi),  %rax           # 0
    movq    8(%rsi),  %rcx           # 1
    movq    16(%rsi), %rdx           # 2
    movq    24(%rsi), %r8            # 3
    movq    32(%rsi), %r9            # 4
    movq    40(%rsi), %r10           # 5
    movq    48(%rsi), %r11           # 6
    movq    56(%rsi), %rbx           # 7

    # layer 1: (0,2),(1,3),(4,6),(5,7)
    CE %rax, %rdx
    CE %rcx, %r8
    CE %r9,  %r11
    CE %r10, %rbx
    # layer 2: (0,4),(1,5),(2,6),(3,7)
    CE %rax, %r9
    CE %rcx, %r10
    CE %rdx, %r11
    CE %r8,  %rbx
    # layer 3: (0,1),(2,3),(4,5),(6,7)
    CE %rax, %rcx
    CE %rdx, %r8
    CE %r9,  %r10
    CE %r11, %rbx
    # layer 4: (2,4),(3,5)
    CE %rdx, %r9
    CE %r8,  %r10
    # layer 5: (1,4),(3,6)
    CE %rcx, %r9
    CE %r8,  %r11
    # layer 6: (1,2),(3,4),(5,6)
    CE %rcx, %rdx
    CE %r8,  %r9
    CE %r10, %r11

    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jb      .Lloop
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
