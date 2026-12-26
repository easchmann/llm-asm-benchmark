    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    movq  8(%rsp), %r10        # r10 = r

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up registers
    movq  %rdx,  %r12          # r12 = A (current row pointer)
    movq  %rcx,  %r13          # r13 = s
    movq  %r8,   %r14          # r14 = q
    movq  %r9,   %r15          # r15 = p
    movq  %rdi,  %r11          # r11 = m

    # Compute m & -4 for vector loop bound
    movq  %r11, %rbx
    andq  $-4, %rbx

    # ---------------------------------------------------------
    # Clear s to zero (m doubles)
    # ---------------------------------------------------------
    xorl  %eax, %eax           # j = 0

1:  cmpq  %rbx, %rax
    jge   2f
    vpxor %ymm0, %ymm0
    vmovdqu %ymm0, (%r13, %rax, 8)
    addq  $4, %rax
    jmp   1b
2:  cmpq  %r11, %rax
    jge   3f
    movsd $0x0, (%r13, %rax, 8)
    addq  $1, %rax
    jmp   2b
3:

    # ---------------------------------------------------------
    # Main loop: for each row i = 0 .. n-1
    # ---------------------------------------------------------
    # rsi = remaining rows (initially n)
    # r12 = pointer to current row of A
    # r10 = pointer to r[i]
    # r14 = pointer to q[i]

4:  cmpq  $0, %rsi
    je    5f

    # Broadcast r[i] into ymm3
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Initialize accumulator for q[i] (we'll use scalar accumulation)
    vpxor   %xmm2, %xmm2       # xmm2 = 0.0

    # Vector part: j from 0 while j < (m & -4), step 4
    xorl    %eax, %eax          # j = 0
    movq    %rbx, %rcx          # rcx = m & -4 (loop bound)

6:  cmpq    %rcx, %rax
    jge     7f

    # Load 4 doubles from A[i][j..j+3]
    vmovupd (%r12, %rax, 8), %ymm0

    # Load 4 doubles from p[j..j+3]
    vmovupd (%r15, %rax, 8), %ymm1

    # q_acc += sum of A[i][j..j+3] * p[j..j+3]
    # Compute element-wise products, then reduce and add to xmm2
    vmulpd  %ymm1, %ymm0, %ymm0
    # Reduce ymm0 to scalar: add high 128 to low 128, then sum two doubles
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %ymm0, %ymm0
    # Now xmm0 has [a0+a2, a1+a3, ...]
    movhlps %xmm0, %xmm1        # xmm1 = [a1+a3, a0+a2, ...]
    addsd   %xmm1, %xmm0        # xmm0 = (a0+a2) + (a1+a3) = a0+a1+a2+a3
    addsd   %xmm0, %xmm2        # xmm2 += row dot product

    # s[j..j+3] += A[i][j..j+3] * r[i]
    # ymm3 = broadcast r[i]
    vmovupd (%r12, %rax, 8), %ymm1   # reload A values
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r13, %rax, 8), %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13, %rax, 8)

    addq    $4, %rax
    jmp     6b
7:

    # Scalar part: j from rax while j < m
8:  cmpq    %r11, %rax
    jge     9f

    # Load A[i][j]
    movsd   (%r12, %rax, 8), %xmm0
    # Load p[j]
    movsd   (%r15, %rax, 8), %xmm1
    # q_acc += A[i][j] * p[j]
    vmulsd  %xmm1, %xmm0, %xmm0
    addsd   %xmm0, %xmm2

    # s[j] += A[i][j] * r[i]
    movsd   (%r10), %xmm1         # r[i]
    movsd   (%r12, %rax, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    addsd   (%r13, %rax, 8), %xmm0
    movsd   %xmm0, (%r13, %rax, 8)

    addq    $1, %rax
    jmp     8b
9:

    # Store q[i]
    movsd   %xmm2, (%r14)

    # Advance pointers
    movq    %r11, %rax
    salq    $3, %rax              # rax = m * 8
    addq    %rax, %r12            # next row of A
    addq    $8, %r10              # next r
    addq    $8, %r14              # next q
    decq    %rsi
    jmp     4b
5:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
