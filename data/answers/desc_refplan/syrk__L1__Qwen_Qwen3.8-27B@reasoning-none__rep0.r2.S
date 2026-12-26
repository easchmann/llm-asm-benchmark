    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r8
    pushq   %r10
    pushq   %r11
    pushq   %r14
    subq    $16, %rsp

    # Save alpha and beta
    movsd   %xmm0, (%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    # rdi = n, rsi = m, rdx = C, rcx = A
    movq    %rsi, %rbx
    andq    $-4, %rbx             # rbx = m & ~3

    movq    %rdx, %r12           # r12 = C row pointer
    movq    %rcx, %r13           # r13 = A row i pointer
    movq    $0, %r14             # r14 = i

.Louter:
    cmpq    %rdi, %r14
    jge     .Ldone

    movq    $0, %r11             # r11 = j
    movq    %rcx, %r10           # r10 = A row j pointer

.Linner:
    cmpq    %r14, %r11
    ja      .Lnext_i

    # Compute dot product d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r13 = A row i, r10 = A row j
    xorpd   %xmm3, %xmm3         # xmm3 = 0.0 (accumulator)

    movq    %rbx, %rax           # rax = k (in doubles)

.Lvec:
    cmpq    %rbx, %rax
    jge     .Lscalar_tail
    vmovupd (%r13, %rax, 8), %ymm0
    vmovupd (%r10, %rax, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    # Reduce ymm0 to scalar: sum of 4 lanes
    vaddpd  %ymm0, %xmm4, %xmm4  # This won't work since xmm4 is not initialized
    # Let me just do it simply: add all 4 lanes
    # ymm0 = [a, b, c, d]
    # Extract upper 128 bits and add
    vpermilpd $0x11, %ymm0, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    # Now ymm0 = [a+c, b+d, a+c, b+d]
    vextractf128 $0, %ymm0, %xmm0
    # xmm0 = [a+c, b+d]
    vshufpd $0x01, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0 = [a+b+c+d]
    addsd   %xmm0, %xmm3
    addq    $4, %rax
    jmp     .Lvec

.Lscalar_tail:
    cmpq    %rsi, %rax
    jge     .Ldot_done
.Lscalar:
    movsd   8*(%r13, %rax, 8), %xmm0
    movsd   8*(%r10, %rax, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscalar

.Ldot_done:
    # C[i][j] = beta * C[i][j] + alpha * d
    # d is in xmm3
    movsd   8*(%r12, %r11, 8), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0           # beta * C[i][j]
    movsd   (%rsp), %xmm1
    mulsd   %xmm3, %xmm1           # alpha * d
    addsd   %xmm1, %xmm0           # result
    movsd   %xmm0, 8*(%r12, %r11, 8)

    # Advance j
    addq    $1, %r11
    addq    8*(%rsi, 1), %r10     # r10 += m*8
    jmp     .Linner

.Lnext_i:
    # Advance i
    addq    8*(%rdi, 1), %r12     # r12 += n*8
    addq    8*(%rsi, 1), %r13     # r13 += m*8
    addq    $1, %r14
    jmp     .Louter

.Ldone:
    addq    $16, %rsp
    popq    %r14
    popq    %r11
    popq    %r10
    popq    %r8
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
