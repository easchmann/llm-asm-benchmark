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
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments to callee-saved / scratch registers
    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = m
    movq    %rdx, %r14     # r14 = C base pointer
    movq    %rcx, %r15     # r15 = A base pointer

    # Compute row strides in bytes
    movq    %r13, %r8
    shlq    $3, %r8        # r8 = m * 8 (A row stride)
    movq    %r12, %r9
    shlq    $3, %r9        # r9 = n * 8 (C row stride)

    # Broadcast alpha into all 8 lanes of ymm0
    vmovsd  %xmm0, %ymm0
    vshufpd $0, %ymm0, %ymm0

    # i = 0
    xorl    %eax, %eax
.Li:
    cmpq    %r12, %rax
    jge     .Ldone

    # rbx = A + i * (m*8)  -- start of row i of A
    movq    %rax, %rbx
    imulq   %r8, %rbx
    addq    %r15, %rbx

    # rdx = A  -- start of row j=0 of A
    movq    %r15, %rdx

    # rsi = C + i * (n*8)  -- start of row i of C
    movq    %rax, %rsi
    imulq   %r9, %rsi
    addq    %r14, %rsi

    # j = 0
    xorl    %ecx, %ecx
.Lj:
    # --- Compute dot = A[i,0..m-1] . A[j,0..m-1] ---
    movq    %rbx, %rbp           # rbp  = ptr into A[i,*]
    movq    %rdx, %r10           # r10  = ptr into A[j,*]

    # r11 = number of full 8-element chunks
    movq    %r13, %r11
    shrq    $3, %r11

    vpxorpd %ymm2, %ymm2, %ymm2  # vector accumulator = 0
    vpxorpd %xmm5, %xmm5, %xmm5  # scalar tail accumulator = 0

    # Main 8-wide loop
    testq   %r11, %r11
    je      .Ltail
.Linner:
    vmovupd %ymm3, (%rbp)
    vmovupd %ymm4, (%r10)
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $64, %rbp
    addq    $64, %r10
    decq    %r11
    jne     .Linner

    # Tail: process (m % 8) remaining scalar elements
.Ltail:
    movq    %r13, %r11
    andq    $7, %r11
    testq   %r11, %r11
    je      .Lhsum
.Ltail_loop:
    movsd   %xmm3, (%rbp)
    movsd   %xmm4, (%r10)
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    addq    $8, %rbp
    addq    $8, %r10
    decq    %r11
    jne     .Ltail_loop

    # --- Horizontal sum of 8 lanes of ymm2 ---
.Lhsum:
    vextractf128 %xmm6, %ymm2, 1       # xmm6 = [a4, a5, a6, a7]
    vaddpd   %xmm6, %xmm2, %xmm6     # xmm6 = [a0+a4, a1+a5, a2+a6, a3+a7]
    vshufpd  $0x4e, %xmm6, %xmm7     # xmm7 = [a2+a6, a3+a7, a0+a4, a1+a5]
    vaddpd   %xmm7, %xmm6, %xmm6     # xmm6 = [s0, s1, s0, s1]
    vshufpd  $0x55, %xmm6, %xmm7     # xmm7 = [s1, s0, s1, s0]
    vaddpd   %xmm7, %xmm6, %xmm6     # xmm6 = [total, total, total, total]

    # Add tail contribution
    vaddsd   %xmm5, %xmm6, %xmm6     # xmm6[0] = full dot product

    # --- C[i,j] = beta * C[i,j] + alpha * dot ---
    movsd    %xmm7, (%rsi)           # xmm7 = C[i,j]
    vmulsd   %xmm1, %xmm7, %xmm7    # xmm7 = beta * C[i,j]
    vmulsd   %xmm0, %xmm6, %xmm6    # xmm6 = alpha * dot
    vaddsd   %xmm7, %xmm6, %xmm6    # xmm6 = beta*C[i,j] + alpha*dot
    movsd    %xmm6, (%rsi)           # store result

    # --- Advance to next j ---
    addq     %r8, %rdx              # rdx += m*8
    addq     $8, %rsi               # rsi += 8
    incl     %ecx                   # j++
    cmpl     %eax, %ecx
    jle      .Lj

    # Next i
    incl     %eax
    jmp      .Li

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
