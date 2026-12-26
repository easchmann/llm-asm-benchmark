    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # System V calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp (unused)
    # r8  = x
    # r9  = y

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r10          # r10 = n
    mov     %rsi, %r12          # r12 = A row pointer (current)
    mov     %rdx, %r13          # r13 = B row pointer (current)
    mov     %r8,  %rbx          # rbx = x base
    mov     %r9,  %rbp          # rbp = y base

    # Save alpha and beta in persistent SSE regs.
    vmovsd  %xmm0, %xmm12       # xmm12 = alpha
    vmovsd  %xmm1, %xmm13       # xmm13 = beta

    # row stride in bytes = 8*n
    mov     %r10, %r11
    shl     $3, %r11            # r11 = 8*n

    xor     %r9, %r9            # r9 = i = 0

.Lrow_start:
    cmp     %r10, %r9
    jge     .Ldone

    mov     %rbx, %rdx          # rdx = &x[0]
    mov     %r12, %rax          # rax = &A[i][0]
    mov     %r13, %rsi          # rsi = &B[i][0]

    # Separate vector and scalar accumulators.  Scalar and vector ops
    # clobber the upper 128 bits of the destination YMM register
    # differently, so they must not share a destination register.
    vpxor   %ymm0, %ymm0, %ymm0     # vector accA
    vpxor   %ymm1, %ymm1, %ymm1     # vector accB
    vpxor   %ymm2, %ymm2, %ymm2     # scalar accA
    vpxor   %ymm3, %ymm3, %ymm3     # scalar accB

    mov     %r10, %rcx          # rcx = remaining
    cmp     $4, %rcx
    jl      .Lscalar_start

.Lvec_loop:
    vmovupd (%rdx), %ymm4           # x[j..j+3]
    vmovupd (%rax), %ymm5           # A[i][j..j+3]
    vmovupd (%rsi), %ymm6           # B[i][j..j+3]

    vmulpd  %ymm4, %ymm5, %ymm5     # ymm5 = A * x
    vmulpd  %ymm4, %ymm6, %ymm6     # ymm6 = B * x

    vaddpd  %ymm5, %ymm0, %ymm0     # accA += ...
    vaddpd  %ymm6, %ymm1, %ymm1     # accB += ...

    subq    $4, %rcx
    addq    $32, %rax
    addq    $32, %rsi
    addq    $32, %rdx

    cmp     $4, %rcx
    jge     .Lvec_loop

.Lscalar_start:
    test    %rcx, %rcx
    jz      .Lrow_finalize

.Lscalar_loop:
    vmovsd  (%rdx), %xmm4           # x[j]
    vmulsd  (%rax), %xmm4, %xmm5    # A * x
    vmulsd  (%rsi), %xmm4, %xmm6    # B * x

    vaddsd  %xmm5, %xmm2, %xmm2     # scalar accA += ...
    vaddsd  %xmm6, %xmm3, %xmm3     # scalar accB += ...

    subq    $1, %rcx
    addq    $8, %rax
    addq    $8, %rsi
    addq    $8, %rdx

    test    %rcx, %rcx
    jnz     .Lscalar_loop

.Lrow_finalize:
    # Horizontal sum of ymm0 (vector accA) into xmm0 low lane.
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Horizontal sum of ymm1 (vector accB) into xmm1 low lane.
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Combine vector sums with scalar tails (xmm2 low, xmm3 low).
    vaddsd  %xmm2, %xmm0, %xmm0     # total A = vecA + scalarA
    vaddsd  %xmm3, %xmm1, %xmm1     # total B = vecB + scalarB

    vmulsd  %xmm12, %xmm0, %xmm0    # alpha * totalA
    vmulsd  %xmm13, %xmm1, %xmm1    # beta  * totalB
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbp, %r9, 8)   # y[i] = result

    addq    %r11, %r12              # advance A row pointer
    addq    %r11, %r13              # advance B row pointer
    inc     %r9
    jmp     .Lrow_start

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
