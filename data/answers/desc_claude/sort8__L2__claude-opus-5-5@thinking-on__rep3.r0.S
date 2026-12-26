    .text
    .globl  sort8
    .type   sort8, @function

# CSWAP x, y : afterwards x <= y (signed)
.macro CSWAP x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
.endm

# void sort8(long n, long *a)
#   rdi = n, rsi = a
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

    # Batcher odd-even merge sort network for 8 elements (19 CEs)
    # v0=rax v1=rbx v2=rcx v3=rdx v4=r8 v5=r9 v6=r10 v7=r11

    # layer 1: (0,1),(2,3),(4,5),(6,7)
    CSWAP   %rax, %rbx
    CSWAP   %rcx, %rdx
    CSWAP   %r8,  %r9
    CSWAP   %r10, %r11
    # layer 2: (0,2),(1,3),(4,6),(5,7)
    CSWAP   %rax, %rcx
    CSWAP   %rbx, %rdx
    CSWAP   %r8,  %r10
    CSWAP   %r9,  %r11
    # layer 3: (1,2),(5,6)
    CSWAP   %rbx, %rcx
    CSWAP   %r9,  %r10
    # layer 4: (0,4),(1,5),(2,6),(3,7)
    CSWAP   %rax, %r8
    CSWAP   %rbx, %r9
    CSWAP   %rcx, %r10
    CSWAP   %rdx, %r11
    # layer 5: (2,4),(3,5)
    CSWAP   %rcx, %r8
    CSWAP   %rdx, %r9
    # layer 6: (1,2),(3,4),(5,6)
    CSWAP   %rbx, %rcx
    CSWAP   %rdx, %r8
    CSWAP   %r9,  %r10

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

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
