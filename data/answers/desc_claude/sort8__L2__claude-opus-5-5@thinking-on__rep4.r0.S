    .text
    .globl sort8
    .type sort8, @function

# Compare-exchange: afterwards x <= y (signed 64-bit).
# Uses %r12 as a scratch register.
.macro CX x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
.endm

# void sort8(long n, long *a)
#   %rdi = n (positive multiple of 8), %rsi = a
sort8:
    pushq   %rbx
    pushq   %r12
    shrq    $3, %rdi            # number of groups
    jz      .Ldone
.Lloop:
    movq    0(%rsi),  %r8       # v0
    movq    8(%rsi),  %r9       # v1
    movq    16(%rsi), %r10      # v2
    movq    24(%rsi), %r11      # v3
    movq    32(%rsi), %rax      # v4
    movq    40(%rsi), %rcx      # v5
    movq    48(%rsi), %rdx      # v6
    movq    56(%rsi), %rbx      # v7

    # layer 1: (0,2),(1,3),(4,6),(5,7)
    CX %r8,  %r10
    CX %r9,  %r11
    CX %rax, %rdx
    CX %rcx, %rbx
    # layer 2: (0,4),(1,5),(2,6),(3,7)
    CX %r8,  %rax
    CX %r9,  %rcx
    CX %r10, %rdx
    CX %r11, %rbx
    # layer 3: (0,1),(2,3),(4,5),(6,7)
    CX %r8,  %r9
    CX %r10, %r11
    CX %rax, %rcx
    CX %rdx, %rbx
    # layer 4: (2,4),(3,5)
    CX %r10, %rax
    CX %r11, %rcx
    # layer 5: (1,4),(3,6)
    CX %r9,  %rax
    CX %r11, %rdx
    # layer 6: (1,2),(3,4),(5,6)
    CX %r9,  %r10
    CX %r11, %rax
    CX %rcx, %rdx

    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %rax, 32(%rsi)
    movq    %rcx, 40(%rsi)
    movq    %rdx, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lloop
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
