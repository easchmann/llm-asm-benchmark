    .text
    .globl  sort8
    .type   sort8, @function

# Compare-exchange: after this, \x = min(x, y) and \y = max(x, y) (signed).
# %r12 holds the old \x so it can be moved into \y if they swap.
.macro CE x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovgq  \y, \x
    cmovgq  %r12, \y
.endm

# void sort8(long n, long *a)
#   %rdi = n, %rsi = a
sort8:
    testq   %rdi, %rdi
    jle     .Lret
    pushq   %rbx
    pushq   %r12
    leaq    (%rsi,%rdi,8), %rdi        # end pointer
.Lloop:
    movq    0(%rsi),  %rax             # v0
    movq    8(%rsi),  %rbx             # v1
    movq    16(%rsi), %rcx             # v2
    movq    24(%rsi), %rdx             # v3
    movq    32(%rsi), %r8              # v4
    movq    40(%rsi), %r9              # v5
    movq    48(%rsi), %r10             # v6
    movq    56(%rsi), %r11             # v7

    CE %rax, %rbx      # 0,1
    CE %rcx, %rdx      # 2,3
    CE %r8,  %r9       # 4,5
    CE %r10, %r11      # 6,7
    CE %rax, %rcx      # 0,2
    CE %rbx, %rdx      # 1,3
    CE %r8,  %r10      # 4,6
    CE %r9,  %r11      # 5,7
    CE %rbx, %rcx      # 1,2
    CE %r9,  %r10      # 5,6
    CE %rax, %r8       # 0,4
    CE %rdx, %r11      # 3,7
    CE %rbx, %r9       # 1,5
    CE %rcx, %r10      # 2,6
    CE %rbx, %r8       # 1,4
    CE %rdx, %r10      # 3,6
    CE %rcx, %r8       # 2,4
    CE %rdx, %r9       # 3,5
    CE %rdx, %r8       # 3,4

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

    popq    %r12
    popq    %rbx
.Lret:
    ret
    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
