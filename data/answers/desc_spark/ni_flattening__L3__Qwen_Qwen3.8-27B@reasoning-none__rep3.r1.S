    .text
    .globl ni_flattening
    .type ni_flattening, @function

    .section .rodata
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
    .quad -0.0          # 0x8000000000000000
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

    # Load constants
    movsd   .LC6(%rip), %xmm6   # 1e-99
    movsd   .LC5(%rip), %xmm5   # 0.50
    movsd   .LC4(%rip), %xmm4   # 0.75
    movsd   .LC3(%rip), %xmm3   # 0.10
    movsd   .LC2(%rip), %xmm2   # 0.85
    movsd   .LC1(%rip), %xmm1   # 1.0
    movsd   .LC0(%rip), %xmm0   # 0.0

    # Save constants in callee-saved registers? No, they are in xmm0-xmm6.
    # We'll need to reload or save to stack. Let's save to stack.
    # Stack layout (negative offsets from rbp):
    # -8: 0.0
    # -16: 1.0
    # -24: 0.85
    # -32: 0.10
    # -40: 0.75
    # -48: 0.50
    # -56: 1e-99

    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)
    movsd   %xmm2, -24(%rbp)
    movsd   %xmm3, -32(%rbp)
    movsd   %xmm4, -40(%rbp)
    movsd   %xmm5, -48(%rbp)
    movsd   %xmm6, -56(%rbp)

    # Load sign mask for absolute value
    movq    .LC7(%rip), %xmm15  # 0x8000000000000000 in both halves

    # Loop
    movq    %r12, %rax
    cmpq    $0, %rax
    jle     .Ldone

    xorl    %ecx, %ecx          # i = 0

.Lloop:
    # i is in ecx
    movq    %rcx, %rax
    # Compute base = r13 + 7*i*8
    leaq    (%r13, %rax, 8), %rbx
    # rbx = q + 7*i*8 = q[7*i]
    # pressure at i-2: offset = 4 doubles = 32 bytes
    # pressure at i-1: offset = 7*1 + 4 = 11 doubles = 88 bytes
    # pressure at i:   offset = 7*2 + 4 = 18 doubles = 144 bytes
    # gamma at i:      offset = 7*2 + 5 = 19 doubles = 152 bytes
    # x-vel at i:      offset = 7*2 + 1 = 15 doubles = 120 bytes
    # pressure at i+1: offset = 7*3 + 4 = 25 doubles = 200 bytes
    # x-vel at i+1:    offset = 7*3 + 1 = 22 doubles = 176 bytes
    # pressure at i+2: offset = 7*4 + 4 = 32 doubles = 256 bytes

    movsd   32(%rbx), %xmm7      # p_{i-2}
    movsd   88(%rbx), %xmm8      # p_{i-1}
    movsd   144(%rbx), %xmm9     # p_i
    movsd   152(%rbx), %xmm10    # gamma_i
    movsd   120(%rbx), %xmm11    # vx_i
    movsd   200(%rbx), %xmm12    # p_{i+1}
    movsd   176(%rbx), %xmm13    # vx_{i+1}
    movsd   256(%rbx), %xmm14    # p_{i+2}

    # d = |p_{i+1} - p_{i-1}|
    movsd   %xmm12, %xmm0        # p_{i+1}
    subsd   %xmm8, %xmm0         # p_{i+1} - p_{i-1}
    movapd  %xmm0, %xmm1
    andpd   %xmm15, %xmm1        # sign mask
    xorpd   %xmm1, %xmm0         # d in xmm0

    # d_big = |p_{i+2} - p_{i-2}|
    movsd   %xmm14, %xmm1        # p_{i+2}
    subsd   %xmm7, %xmm1         # p_{i+2} - p_{i-2}
    movapd  %xmm1, %xmm2
    andpd   %xmm15, %xmm2        # sign mask
    xorpd   %xmm2, %xmm1         # d_big in xmm1

    # denom = max(d_big, 1e-99)
    movsd   -56(%rbp), %xmm2     # 1e-99
    maxsd   %xmm2, %xmm1         # xmm1 = max(d_big, 1e-99) = denom

    # b = d / denom
    movsd   %xmm0, %xmm2         # save d
    divsd   %xmm1, %xmm2         # b in xmm2

    # z = d / (gamma * p_i)
    movsd   %xmm10, %xmm1        # gamma
    mulsd   %xmm9, %xmm1         # gamma * p_i
    divsd   %xmm1, %xmm0         # z in xmm0 (d / (gamma*p_i))

    # Compare vx_{i+1} < vx_i
    # xmm13 = vx_{i+1}, xmm11 = vx_i
    comisd  %xmm11, %xmm13       # vx_{i+1} - vx_i
    jb      .Ltake_flat          # if vx_{i+1} < vx_i, take flattening
    # else flat[i] = 1.0
    movsd   -16(%rbp), %xmm0     # 1.0
    movsd   %xmm0, (%r14, %rcx, 8)
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lloop
    jmp     .Ldone

.Ltake_flat:
    # Compute (0.85 - b) / 0.10 clamped to [0,1]
    # b is in xmm2
    movsd   -24(%rbp), %xmm1     # 0.85
    subsd   %xmm2, %xmm1         # 0.85 - b
    divsd   -32(%rbp), %xmm1     # (0.85 - b) / 0.10
    # Clamp to [0,1]
    movsd   -8(%rbp), %xmm3      # 0.0
    maxsd   %xmm3, %xmm1         # max(0, x)
    movsd   -16(%rbp), %xmm3     # 1.0
    minsd   %xmm3, %xmm1         # min(1, x)
    # xmm1 = clamped value

    # Compute (0.75 - z) / 0.50 capped at 1
    # z is in xmm0
    movsd   -40(%rbp), %xmm3     # 0.75
    subsd   %xmm0, %xmm3         # 0.75 - z
    divsd   -48(%rbp), %xmm3     # (0.75 - z) / 0.50
    # Cap at 1: min(1, x)
    movsd   -16(%rbp), %xmm0     # 1.0
    minsd   %xmm0, %xmm3         # min(1, x)
    # xmm3 = capped value

    # flat[i] = max(clamped_value, capped_value)
    maxsd   %xmm3, %xmm1         # max(xmm1, xmm3)
    # Cap at 1 again
    movsd   -16(%rbp), %xmm0     # 1.0
    minsd   %xmm0, %xmm1         # min(1, x)

    movsd   %xmm1, (%r14, %rcx, 8)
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
