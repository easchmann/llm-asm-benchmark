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
    # rcx = tmp
    # r8  = x
    # r9  = y

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10              # r10 = n
    mov     %rsi, %r13              # r13 = A base
    mov     %rdx, %r14              # r14 = B base
    mov     %r8,  %rbx              # rbx = x base
    mov     %r9,  %rbp              # rbp = y base

    vbroadcastsd %xmm0, %ymm8       # ymm8 = alpha broadcast
    vbroadcastsd %xmm1, %ymm9       # ymm9 = beta broadcast

    xor     %r11, %r11              # r11 = i = 0

.Lrow_start:
    cmp     %r10, %r11
    jge     .Ldone

    mov     %r11, %r12
    imul    %r10, %r12              # r12 = i * n

    lea     (%r13, %r12, 8), %rax   # rax = &A[i][0]
    lea     (%r14, %r12, 8), %rdi   # rdi = &B[i][0]
    mov     %rbx, %rdx              # rdx = x[0]

    vpxor   %ymm0, %ymm0, %ymm0     # accA
    vpxor   %ymm1, %ymm1, %ymm1     # accB

    mov     %r10, %rcx              # rcx = n
    cmp     $4, %rcx
    jl      .Lscalar_loop_start

.Lvec_loop:
    vmovupd (%rdx), %ymm2           # x[j..j+3]
    vmovupd (%rax), %ymm3           # A[i][j..j+3]
    vmovupd (%rdi), %ymm4           # B[i][j..j+3]

    vmulpd  %ymm2, %ymm3, %ymm3     # A * x
    vmulpd  %ymm2, %ymm4, %ymm4     # B * x

    vaddpd  %ymm3, %ymm0, %ymm0     # accA += ...
    vaddpd  %ymm4, %ymm1, %ymm1     # accB += ...

    subq    $4, %rcx
    addq    $32, %rax
    addq    $32, %rdi
    addq    $32, %rdx

    cmp     $4, %rcx
    jge     .Lvec_loop

.Lscalar_loop_start:
    test    %rcx, %rcx
    jz      .Lrow_finalize

.Lscalar_loop:
    vmovsd  (%rdx), %xmm2           # x[j]
    vmulsd  (%rax), %xmm2, %xmm3    # A * x
    vmulsd  (%rdi), %xmm2, %xmm4    # B * x

    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm1, %xmm1

    subq    $1, %rcx
    addq    $8, %rax
    addq    $8, %rdi
    addq    $8, %rdx

    test    %rcx, %rcx
    jnz     .Lscalar_loop

.Lrow_finalize:
    # Horizontal sum of ymm0 and ymm1
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    vmulsd  %xmm8, %xmm0, %xmm10    # alpha * accA (low lane of ymm8)
    vmulsd  %xmm9, %xmm1, %xmm11    # beta  * accB (low lane of ymm9)
    vaddsd  %xmm11, %xmm10, %xmm10

    vmovsd  %xmm10, (%rbp, %r11, 8) # y[i] = result

    inc     %r11
    jmp     .Lrow_start

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp

    ret
