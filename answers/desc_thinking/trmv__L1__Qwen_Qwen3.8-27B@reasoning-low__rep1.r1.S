    .text
    .globl trmv
    .type trmv, @function
    .size trmv, .-trmv

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %rbx        # rbx = L
    movq    %rdx, %r12        # r12 = x
    movq    %rcx, %r13        # r13 = y

    xorl    %r15d, %r15d      # r15 = i = 0
.Lrow_loop:
    cmpq    %r14, %r15
    jge     .Ldone

    # Compute pointer to start of row i: L + i*n*8
    imulq   %r14, %r15, %r16
    leaq    (%rbx, %r16, 8), %r16   # r16 = &L[i*n]

    movq    %r12, %r17        # r17 = x pointer

    # chunks = (i+1) / 4
    leal    1(%r15), %ecx
    shrl    $2, %ecx

    vxorps  %ymm0, %ymm0, %ymm0   # accumulator = 0

    # Main body: process 4 doubles at a time
    testl   %ecx, %ecx
    jz      .Ltail_check
.Lmain_loop:
    vmovupd (%r16), %ymm1         # ymm1 = L[i][j..j+3]
    vmulpd  (%r17), %ymm1, %ymm1  # ymm1 *= x[j..j+3]
    vaddpd  %ymm0, %ymm0, %ymm1   # ymm0 += ymm1
    addq    $32, %r16
    addq    $32, %r17
    decl    %ecx
    jnz     .Lmain_loop

.Ltail_check:
    # tail = (i+1) % 4
    leal    1(%r15), %eax
    andl    $3, %eax
    testl   %eax, %eax
    jz      .Lhoriz_sum

.Ltail_loop:
    movsd   (%r16), %xmm1         # xmm1 = L[i][j]
    mulsd   (%r17), %xmm1         # xmm1 *= x[j]
    addsd   %xmm1, %xmm0          # ymm0[0] += xmm1
    addq    $8, %r16
    addq    $8, %r17
    decl    %eax
    jnz     .Ltail_loop

.Lhoriz_sum:
    # Horizontal sum of ymm0 = [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [c, d]
    vextractf128 $0, %ymm0, %xmm0  # xmm0 = [a, b]
    addpd       %xmm1, %xmm0       # xmm0 = [a+c, b+d]
    movhlps     %xmm0, %xmm1       # xmm1 = [b+d, b+d]
    addsd       %xmm1, %xmm0       # xmm0[0] = a+b+c+d

    # Store y[i]
    movsd   %xmm0, (%r13, %r15, 8)

    incq    %r15
    jmp     .Lrow_loop

.Ldone:
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
