    .text
    .globl sort8

    # CMPSWAP a, b : ensures value in register `a` <= value in register `b`
    # (signed 64-bit compare-exchange). Uses %rax, %rcx, %rdx as scratch.
    .macro CMPSWAP a, b
        movq %\a, %rax
        movq %\b, %rcx
        cmpq %rcx, %rax      # flags = rax - rcx  (i.e. a - b)
        movq %rax, %rdx      # rdx = original a
        cmovg %rcx, %rax     # if a > b: rax = b   -> rax = min(a,b)
        cmovg %rdx, %rcx     # if a > b: rcx = a   -> rcx = max(a,b)
        movq %rax, %\a
        movq %rcx, %\b
    .endm

sort8:
    # rdi = n, rsi = a
    testq   %rdi, %rdi
    jz      .Lret

    push    %r12
    push    %r13
    push    %r14
    push    %r15

.Lloop:
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    # Optimal 19-comparator sorting network for 8 elements
    # (register i <-> array index i-8, i.e. r8=idx0 ... r15=idx7)

    CMPSWAP r8, r9
    CMPSWAP r10, r11
    CMPSWAP r12, r13
    CMPSWAP r14, r15

    CMPSWAP r8, r10
    CMPSWAP r9, r11
    CMPSWAP r12, r14
    CMPSWAP r13, r15

    CMPSWAP r9, r10
    CMPSWAP r13, r14
    CMPSWAP r8, r12
    CMPSWAP r11, r15

    CMPSWAP r9, r13
    CMPSWAP r10, r14

    CMPSWAP r9, r12
    CMPSWAP r11, r14

    CMPSWAP r10, r12
    CMPSWAP r11, r13

    CMPSWAP r11, r12

    movq    %r8, 0(%rsi)
    movq    %r9, 8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    subq    $8, %rdi
    jnz     .Lloop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12

.Lret:
    ret
