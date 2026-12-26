    .code64
    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8            # r8  = n
    movq    %rsi, %r9            # r9  = L
    movq    %rdx, %r10           # r10 = x
    movq    %rcx, %r11           # r11 = y
    xorl    %r12d, %r12d         # r12 = i = 0

.Louter:
    cmpq    %r12, %r8
    jae     .Ldone

    # r13 = &L[i*n] (byte address of row i)
    movq    %r12, %r13
    imulq   %r8, %r13            # r13 = i * n
    leaq    (%r9, %r13, 8), %r13 # r13 = L + i*n*8

    # r14 = i + 1 (number of active elements in row i)
    leaq    1(%r12), %r14

    # r15 = (i+1) / 4 (number of 4-double YMM blocks)
    # r14 = (i+1) % 4 (remaining scalar elements)
    movq    %r14, %r15
    shrq    $2, %r15
    andq    $3, %r14

    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = 0.0 (accumulator)
    xorl    %rax, %rax           # rax = 0 (byte offset into row)

.Lvinner:
    testq   %r15, %r15
    jz      .Ltail

    vmovupd (%r13, %rax, 1), %ymm1 # load 4 L elements
    vmovupd (%r10, %rax, 1), %ymm2 # load 4 x elements
    vmulpd  %ymm2, %ymm1, %ymm3  # ymm3 = x * L (element-wise)
    vaddpd  %ymm3, %ymm0, %ymm0  # accumulate

    addq    $32, %rax
    decq    %r15
    jnz     .Lvinner

.Ltail:
    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits
    vextractf128 $0, %ymm0, %xmm0  # xmm0 = low 128 bits
    vaddpd     %xmm1, %xmm0, %xmm0 # xmm0 = [d0+d2, d1+d3]
    vpermilpd  $0x01, %xmm0, %xmm1 # xmm1 = [d1+d3, d0+d2]
    vaddpd     %xmm1, %xmm0, %xmm0 # xmm0 = [sum, sum]

    # Scalar tail: process remaining r14 elements
.Ltail_loop:
    testq   %r14, %r14
    jz      .Lstore
    movsd   (%r13, %rax), %xmm2
    mulsd   (%r10, %rax), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rax
    decq    %r14
    jmp     .Ltail_loop

.Lstore:
    movsd   %xmm0, (%r11, %r12, 8)
    incq    %r12
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size trmv, . - trmv
    .section .note.GNU-stack, "", @progbits
