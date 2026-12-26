    .file   "syrk.S"
    .globl  syrk
    .type   syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V ABI: n→RDI, m→RSI, alpha→XMM0, beta→XMM1, C→RDX, A→RCX
    movq    %rdi, %r12         # r12 = n
    movq    %rsi, %r13         # r13 = m
    # XMM0 = alpha, XMM1 = beta (keep in place)
    movq    %rdx, %r14         # r14 = C base
    movq    %rcx, %r15         # r15 = A base

    movq    %r13, %rbx
    shlq    $3, %rbx           # rbx = m * 8 (A row stride in bytes)
    movq    %r12, %rbp
    shlq    $3, %rbp           # rbp = n * 8 (C row stride in bytes)

    xorl    %eax, %eax
.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    # rsi = A + i * (m*8)  -- start of row i of A
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    leaq    (%r15, %rdx), %rsi

    # r8 = C + i * (n*8)  -- start of row i of C (column 0)
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%r14, %rdx), %r8

    xorl    %ecx, %ecx
.Linner:
    # rdi = A + j * (m*8)  -- start of row j of A
    movq    %rcx, %rdx
    imulq   %rbx, %rdx
    leaq    (%r15, %rdx), %rdi

    # --- Dot product: dot = sum_{k=0}^{m-1} A[i][k] * A[j][k] ---
    movq    %r13, %r10
    shrq    $3, %r10           # r10 = m / 8 (full 8-element groups)

    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0 (256-bit accumulator)
    vpxor   %xmm3, %xmm3, %xmm3   # xmm3 = 0 (scalar tail accumulator)

    testq   %r10, %r10
    je      .Ltail
.Ldot:
    vmovupd %ymm4, (%rsi)       # load 8 doubles from A[i, *]
    vmovupd %ymm5, (%rdi)       # load 8 doubles from A[j, *]
    vmulpd  %ymm4, %ymm5, %ymm5 # element-wise product
    vaddpd  %ymm5, %ymm2, %ymm2 # accumulate
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %r10
    jne     .Ldot

.Ltail:
    movq    %r13, %r10
    andq    $7, %r10           # r10 = m % 8
    testq   %r10, %r10
    je      .Lhsum
.Ltail_loop:
    movsd   %xmm6, (%rsi)
    movsd   %xmm7, (%rdi)
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r10
    jne     .Ltail_loop

.Lhsum:
    # Horizontal sum of 8 doubles in ymm2
    # xmm4 = lower half [a0,a1,a2,a3], upper half = [a4,a5,a6,a7]
    vextractf128 $1, %ymm2, %xmm10   # xmm10 = [a4,a5,a6,a7]
    vaddpd       %xmm10, %xmm4, %xmm10 # xmm10 = [a0+a4, a1+a5, a2+a6, a3+a7]
    vaddsd       %xmm3, %xmm10, %xmm10  # add tail contribution

    # Sum 4 elements of xmm10: [s0, s1, s2, s3] -> s0+s1+s2+s3
    vmovlpd      %xmm10, %xmm11       # xmm11 = [s0, s1, 0, 0]
    vmovhpd      %xmm10, %xmm10       # xmm10 = [s2, s3, 0, 0]
    vaddpd       %xmm10, %xmm11, %xmm11 # xmm11 = [s0+s2, s1+s3, ...]
    vmovhpd      %xmm11, %xmm10       # xmm10 = [s1+s3, 0, 0, 0]
    vaddsd       %xmm10, %xmm11, %xmm11 # xmm11[0] = total dot product

    # C[i,j] = beta * C[i,j] + alpha * dot
    movsd   %xmm12, (%r8)            # xmm12 = C[i][j]
    vmulsd  %xmm1, %xmm12, %xmm12   # xmm12 = beta * C[i][j]
    vmulsd  %xmm0, %xmm11, %xmm11   # xmm11 = alpha * dot
    vaddsd  %xmm12, %xmm11, %xmm11  # xmm11 = beta*C[i][j] + alpha*dot
    movsd   %xmm11, (%r8)           # store result

    # Advance to next j
    addq    $8, %r8
    incl    %ecx
    cmpl    %eax, %ecx
    jle     .Linner

    # Next i
    incl    %eax
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
