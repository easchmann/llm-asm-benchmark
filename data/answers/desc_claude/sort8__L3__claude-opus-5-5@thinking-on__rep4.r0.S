    .text
    .globl  sort8
    .type   sort8, @function

# CE x, y : after this, x <= y (signed 64-bit)
.macro CE x, y
    mov     \x, %r12
    cmp     \y, \x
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
    movq    0(%rsi),  %rax             # v0
    movq    8(%rsi),  %rcx             # v1
    movq    16(%rsi), %rdx             # v2
    movq    24(%rsi), %r8              # v3
    movq    32(%rsi), %r9              # v4
    movq    40(%rsi), %r10             # v5
    movq    48(%rsi), %r11             # v6
    movq    56(%rsi), %rbx             # v7

    # Batcher odd-even merge sort, 19 comparators
    CE %rax, %rcx      # 0,1
    CE %rdx, %r8       # 2,3
    CE %r9,  %r10      # 4,5
    CE %r11, %rbx      # 6,7

    CE %rax, %rdx      # 0,2
    CE %rcx, %r8       # 1,3
    CE %r9,  %r11      # 4,6
    CE %r10, %rbx      # 5,7

    CE %rcx, %rdx      # 1,2
    CE %r10, %r11      # 5,6

    CE %rax, %r9       # 0,4
    CE %rcx, %r10      # 1,5
    CE %rdx, %r11      # 2,6
    CE %r8,  %rbx      # 3,7

    CE %rdx, %r9       # 2,4
    CE %r8,  %r10      # 3,5

    CE %rcx, %rdx      # 1,2
    CE %r8,  %r9       # 3,4
    CE %r10, %r11      # 5,6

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
