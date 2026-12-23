    .text
    .globl  sort8
    .type   sort8, @function

sort8:
    # Save callee-saved registers used below
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx              # rcx = n
    movq    %rsi, %r9               # r9  = a
    xorq    %rax, %rax              # rax = g = 0

.Lloop:
    cmpq    %rcx, %rax
    jge     .Ldone

    leaq    (%r9, %rax, 8), %r10    # r10 = &a[g]

    # load the 8 longs
    movq    0*8(%r10), %rbx         # v0
    movq    1*8(%r10), %r11         # v1
    movq    2*8(%r10), %r12         # v2
    movq    3*8(%r10), %r13         # v3
    movq    4*8(%r10), %r14         # v4
    movq    5*8(%r10), %r15         # v5
    movq    6*8(%r10), %r8          # v6
    movq    7*8(%r10), %rdi         # v7 (arguments already saved)

    # ---- compare-and-swap sequence ----

    # (0,1)
    movq    %rbx, %rsi
    cmpq    %r11, %rsi
    jle     .L1
    xchgq   %r11, %rsi
.L1:movq    %rsi, %rbx

    # (2,3)
    movq    %r12, %rsi
    cmpq    %r13, %rsi
    jle     .L2
    xchgq   %r13, %rsi
.L2:movq    %rsi, %r12

    # (4,5)
    movq    %r14, %rsi
    cmpq    %r15, %rsi
    jle     .L3
    xchgq   %r15, %rsi
.L3:movq    %rsi, %r14

    # (6,7)
    movq    %r8, %rsi
    cmpq    %rdi, %rsi
    jle     .L4
    xchgq   %rdi, %rsi
.L4:movq    %rsi, %r8

    # (0,2)
    movq    %rbx, %rsi
    cmpq    %r12, %rsi
    jle     .L5
    xchgq   %r12, %rsi
.L5:movq    %rsi, %rbx

    # (1,3)
    movq    %r11, %rsi
    cmpq    %r13, %rsi
    jle     .L6
    xchgq   %r13, %rsi
.L6:movq    %rsi, %r11

    # (4,6)
    movq    %r14, %rsi
    cmpq    %r8, %rsi
    jle     .L7
    xchgq   %r8, %rsi
.L7:movq    %rsi, %r14

    # (5,7)
    movq    %r15, %rsi
    cmpq    %rdi, %rsi
    jle     .L8
    xchgq   %rdi, %rsi
.L8:movq    %rsi, %r15

    # (1,2)
    movq    %r11, %rsi
    cmpq    %r12, %rsi
    jle     .L9
    xchgq   %r12, %rsi
.L9:movq    %rsi, %r11

    # (5,6)
    movq    %r15, %rsi
    cmpq    %r8, %rsi
    jle     .L10
    xchgq   %r8, %rsi
.L10:movq   %rsi, %r15

    # (0,4)
    movq    %rbx, %rsi
    cmpq    %r14, %rsi
    jle     .L11
    xchgq   %r14, %rsi
.L11:movq   %rsi, %rbx

    # (3,7)
    movq    %r13, %rsi
    cmpq    %rdi, %rsi
    jle     .L12
    xchgq   %rdi, %rsi
.L12:movq   %rsi, %r13

    # (1,5)
    movq    %r11, %rsi
    cmpq    %r15, %rsi
    jle     .L13
    xchgq   %r15, %rsi
.L13:movq   %rsi, %r11

    # (2,6)
    movq    %r12, %rsi
    cmpq    %r8, %rsi
    jle     .L14
    xchgq   %r8, %rsi
.L14:movq   %rsi, %r12

    # (1,4)
    movq    %r11, %rsi
    cmpq    %r14, %rsi
    jle     .L15
    xchgq   %r14, %rsi
.L15:movq   %rsi, %r11

    # (3,6)
    movq    %r13, %rsi
    cmpq    %r8, %rsi
    jle     .L16
    xchgq   %r8, %rsi
.L16:movq   %rsi, %r13

    # (2,4)
    movq    %r12, %rsi
    cmpq    %r14, %rsi
    jle     .L17
    xchgq   %r14, %rsi
.L17:movq   %rsi, %r12

    # (3,5)
    movq    %r13, %rsi
    cmpq    %r15, %rsi
    jle     .L18
    xchgq   %r15, %rsi
.L18:movq   %rsi, %r13

    # (3,4)
    movq    %r13, %rsi
    cmpq    %r14, %rsi
    jle     .L19
    xchgq   %r14, %rsi
.L19:movq   %rsi, %r13

    # store back
    movq    %rbx, 0*8(%r10)
    movq    %r11, 1*8(%r10)
    movq    %r12, 2*8(%r10)
    movq    %r13, 3*8(%r10)
    movq    %r14, 4*8(%r10)
    movq    %r15, 5*8(%r10)
    movq    %r8,  6*8(%r10)
    movq    %rdi, 7*8(%r10)

    addq    $8, %rax
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, .-sort8
