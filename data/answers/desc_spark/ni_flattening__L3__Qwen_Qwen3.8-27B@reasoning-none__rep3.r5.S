    .text
    .globl ni_flattening
    .type ni_flattening, @function

    .section .rodata
    .align 8
.LC0:
    .quad 0.0
.LC1:
    .quad 1.0
.LC2:
    .quad 0.85
.LC3:
    .quad 0.10
.LC4:
    .quad 0.75
.LC5:
    .quad 0.50
.LC6:
    .quad 1e-99
.LC7:
    .quad -0.0
    .section .text

ni_flattening:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %rbx
    pushq   %r9
    movq    %rsp, %rbp
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = q
    movq    %rdx, %r14          # r14 = flat

    # Stack layout for constants (aligned)
    # -8:  0.0
    # -16: 1.0
    # -24: 0.85
    # -32: 0.10
    # -40: 0.75
    # -48: 0.50
    # -56: 1e-99

    movsd   .LC0(%rip), %xmm0
    movsd   %xmm0, -8(%rbp)
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm0, -16(%rbp)
    movsd   .LC2(%rip), %xmm0
    movsd   %xmm0, -24(%rbp)
    movsd   .LC3(%rip), %xmm0
    movsd   %xmm0, -32(%rbp)
    movsd   .LC4(%rip), %xmm0
    movsd   %xmm0, -40(%rbp)
    movsd   .LC5(%rip), %xmm0
    movsd   %xmm0, -48(%rbp)
    movsd   .LC6(%rip), %xmm0
    movsd   %xmm0, -56(%rbp)

    # Load sign mask for absolute value: 0x8000000000000000 in both halves
    movq    $-0x8000000000000000, %xmm15

    # Loop
    movq    %r12, %rax
    cmpq    $0, %rax
    jle     .Ldone

    xorl    %ecx, %ecx          # i = 0

.Lloop:
    # i is in ecx
    movq    %rcx, %rax
    imulq   $56, %rcx, %rax     # rax = 56*i
    leaq    (%r13, %rax), %rbx  # rbx = q + 56*i

    # Offsets from rbx:
    # p_{i-2}: 32
    # p_{i-1}: 88
    # p_i:     144
    # gamma_i: 152
    # vx_i:    120
    # p_{i+1}: 200
    # vx_{i+1}: 176
    # p_{i+2}: 256

    movsd   32(%rbx), %xmm7      # p_{i-2}
    movsd   88(%rbx), %xmm8      # p_{i-1}
    movsd   144(%rbx), %xmm9     # p_i
    movsd   152(%rbx), %xmm10    # gamma_i
    movsd   120(%rbx), %xmm11    # vx_i
    movsd   200(%rbx), %xmm12    # p_{i+1}
    movsd   176(%rbx), %xmm13    # vx_{i+1}
    movsd   256(%rbx), %xmm14    # p_{i+2}

    # d = |p_{i+1} - p_{i-1}|
    movsd   %xmm12, %xmm0
    subsd   %xmm8, %xmm0         # p_{i+1} - p_{i-1}
    movapd  %xmm0, %xmm1
    andpd   %xmm15, %xmm1
    xorpd   %xmm1, %xmm0         # d in xmm0

    # d_big = |p_{i+2} - p_{i-2}|
    movsd   %xmm14, %xmm1
    subsd   %xmm7, %xmm1         # p_{i+2} - p_{i-2}
    movapd  %xmm1, %xmm2
    andpd   %xmm15, %xmm2
    xorpd   %xmm2, %xmm1         # d_big in xmm1

    # denom = max(d_big, 1e-99)
    movsd   -56(%rbp), %xmm2
    maxsd   %xmm2, %xmm1         # xmm1 = max(d_big, 1e-99) = denom

    # b = d / denom
    movsd   %xmm0, %xmm2         # save d
    divsd   %xmm1, %xmm2         # b in xmm2

    # z = d / (gamma * p_i)
    movsd   %xmm10, %xmm1        # gamma
    mulsd   %xmm9, %xmm1         # gamma * p_i
    movsd   %xmm0, %xmm3         # d
    divsd   %xmm1, %xmm3         # z in xmm3

    # Compare vx_{i+1} < vx_i
    # xmm13 = vx_{i+1}, xmm11 = vx_i
    comisd  %xmm11, %xmm13       # vx_{i+1} - vx_i
    jae     .Lflat_one           # if vx_{i+1} >= vx_i, flat[i] = 1

.Ltake_flat:
    # Compute (0.85 - b) / 0.10 clamped to [0,1]
    # b is in xmm2
    movsd   -24(%rbp), %xmm1     # 0.85
    subsd   %xmm2, %xmm1         # 0.85 - b
    divsd   -32(%rbp), %xmm1     # (0.85 - b) / 0.10
    # Clamp to [0,1]
    movsd   -8(%rbp), %xmm4      # 0.0
    maxsd   %xmm4, %xmm1         # max(0, x)
    movsd   -16(%rbp), %xmm4     # 1.0
    minsd   %xmm4, %xmm1         # min(1, x)
    # xmm1 = clamped value

    # Compute (0.75 - z) / 0.50 capped at 1
    # z is in xmm3
    movsd   -40(%rbp), %xmm4     # 0.75
    subsd   %xmm3, %xmm4         # 0.75 - z
    divsd   -48(%rbp), %xmm4     # (0.75 - z) / 0.50
    # Cap at 1: min(1, x)
    movsd   -16(%rbp), %xmm3     # 1.0
    minsd   %xmm3, %xmm4         # min(1, x)
    # xmm4 = capped value

    # flat[i] = max(clamped_value, capped_value)
    maxsd   %xmm4, %xmm1         # max(xmm1, xmm4)
    # Cap at 1 again
    movsd   -16(%rbp), %xmm3     # 1.0
    minsd   %xmm3, %xmm1         # min(1, x)

    movsd   %xmm1, (%r14, %rcx, 8)
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lloop
    jmp     .Ldone

.Lflat_one:
    movsd   -16(%rbp), %xmm0     # 1.0
    movsd   %xmm0, (%r14, %rcx, 8)
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lloop

.Ldone:
    popq    %r9
    popq    %rbx
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening
