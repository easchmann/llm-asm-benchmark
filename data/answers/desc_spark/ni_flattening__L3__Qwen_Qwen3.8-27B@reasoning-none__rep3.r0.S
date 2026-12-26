    .text
    .globl ni_flattening
    .type ni_flattening, @function

# Constants
    .lcomm __lc_b_zero, 8        # 0.0
    .lcomm __lc_b_one, 8         # 1.0
    .lcomm __lc_b_085, 8         # 0.85
    .lcomm __lc_b_10, 8          # 0.10
    .lcomm __lc_b_075, 8         # 0.75
    .lcomm __lc_b_50, 8          # 0.50
    .lcomm __lc_b_1e99, 8        # 1e-99

    .section .rodata
    .quad 0.0                     # offset 0
    .quad 1.0                     # offset 8
    .quad 0.85                    # offset 16
    .quad 0.10                    # offset 24
    .quad 0.75                    # offset 32
    .quad 0.50                    # offset 40
    .quad 1e-99                   # offset 48
    .section .text

ni_flattening:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r9
    movq    %rsp, %rbp
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = q
    movq    %rdx, %r14          # r14 = flat

    # Load constants
    leaq    __lc_b_zero(%rip), %r15
    movsd   (%r15), %xmm0       # 0.0
    movsd   8(%r15), %xmm1       # 1.0
    movsd   16(%r15), %xmm2      # 0.85
    movsd   24(%r15), %xmm3      # 0.10
    movsd   32(%r15), %xmm4      # 0.75
    movsd   40(%r15), %xmm5      # 0.50
    movsd   48(%r15), %xmm6      # 1e-99

    # xmm0 = 0.0, xmm1 = 1.0, xmm2 = 0.85, xmm3 = 0.10, xmm4 = 0.75, xmm5 = 0.50, xmm6 = 1e-99
    # Save them to stack for later use? No, we can reload. Let's save in registers that persist.
    # Actually, let's just reload each time we need them, or save in callee-saved regs.
    # Let's save them in memory and reload, or use more registers.
    # We have: rbp, r12, r13, r14, r15, rbx, r9 (saved)
    # Available: rax, rcx, rdx, rsi, rdi, r8, r10, r11
    # XMM: xmm0-xmm15

    # Let's store constants on stack for easy access
    movsd   %xmm0, -8(%rbp)     # 0.0
    movsd   %xmm1, -16(%rbp)    # 1.0
    movsd   %xmm2, -24(%rbp)    # 0.85
    movsd   %xmm3, -32(%rbp)    # 0.10
    movsd   %xmm4, -40(%rbp)    # 0.75
    movsd   %xmm5, -48(%rbp)    # 0.50
    movsd   %xmm6, -56(%rbp)    # 1e-99

    movq    %r12, %rax
    cmpq    $0, %rax
    jle     .Ldone

    xorl    %ecx, %ecx          # i = 0

.Lloop:
    # i is in ecx
    movq    %rcx, %rax
    # Cell index for q: cell number is (i-2) for i-2, (i-1) for i-1, etc.
    # q index for cell c, component v: 7*(c+2)+v
    # Cell i-2: c = i-2, c+2 = i, so q index = 7*i + v
    # Cell i-1: c = i-1, c+2 = i+1, so q index = 7*(i+1) + v
    # Cell i:   c = i,   c+2 = i+2, so q index = 7*(i+2) + v
    # Cell i+1: c = i+1, c+2 = i+3, so q index = 7*(i+3) + v
    # Cell i+2: c = i+2, c+2 = i+4, so q index = 7*(i+4) + v

    # For cell i:
    # pressure at i-1: q[7*(i+1)+4]
    # pressure at i+1: q[7*(i+3)+4]
    # pressure at i-2: q[7*i+4]
    # pressure at i+2: q[7*(i+4)+4]
    # pressure at i:   q[7*(i+2)+4]
    # gamma at i:      q[7*(i+2)+5]
    # x-velocity at i:   q[7*(i+2)+1]
    # x-velocity at i+1: q[7*(i+3)+1]

    # Compute base = r13 + 7*i*8
    leaq    (%r13, %rax, 8), %rbx
    # rbx = q + 7*i*8 = q[7*i]
    # pressure at i-1: offset from rbx = 7*1 + 4 = 11 doubles = 88 bytes
    # pressure at i+1: offset from rbx = 7*3 + 4 = 25 doubles = 200 bytes
    # pressure at i-2: offset from rbx = 7*0 + 4 = 4 doubles = 32 bytes
    # pressure at i+2: offset from rbx = 7*4 + 4 = 32 doubles = 256 bytes
    # pressure at i:   offset from rbx = 7*2 + 4 = 18 doubles = 144 bytes
    # gamma at i:      offset from rbx = 7*2 + 5 = 19 doubles = 152 bytes
    # x-vel at i:      offset from rbx = 7*2 + 1 = 15 doubles = 120 bytes
    # x-vel at i+1:    offset from rbx = 7*3 + 1 = 22 doubles = 176 bytes

    movsd   32(%rbx), %xmm7      # p_{i-2}
    movsd   88(%rbx), %xmm8      # p_{i-1}
    movsd   144(%rbx), %xmm9     # p_i
    movsd   152(%rbx), %xmm10    # gamma_i
    movsd   120(%rbx), %xmm11    # vx_i
    movsd   200(%rbx), %xmm12    # p_{i+1}
    movsd   256(%rbx), %xmm13    # p_{i+2}
    movsd   176(%rbx), %xmm14    # vx_{i+1}

    # d = |p_{i+1} - p_{i-1}|
    # Compute in xmm15 and another
    movsd   %xmm12, %xmm0
    subsd   %xmm8, %xmm0         # p_{i+1} - p_{i-1}
    # abs
    movapd  %xmm0, %xmm1
    andpd   0x8000000000000000(%rip), %xmm1  # mask sign
    xorpd   %xmm1, %xmm0         # abs
    # d is in xmm0

    # d_big = |p_{i+2} - p_{i-2}|
    movsd   %xmm13, %xmm1
    subsd   %xmm7, %xmm1         # p_{i+2} - p_{i-2}
    movapd  %xmm1, %xmm2
    andpd   0x8000000000000000(%rip), %xmm2
    xorpd   %xmm2, %xmm1         # abs, d_big in xmm1

    # denom = max(|d_big|, 1e-99)
    # We need max of two values
    maxsd   -56(%rbp), %xmm1     # max(d_big, 1e-99)
    # xmm1 = denom

    # b = d / denom
    divsd   %xmm1, %xmm0         # b in xmm0

    # z = d / (gamma * p_i)
    # Compute gamma * p_i
    movsd   %xmm10, %xmm2
    mulsd   %xmm9, %xmm2         # gamma * p_i
    # z = d / (gamma * p_i)
    movsd   %xmm0, %xmm3         # save d? No, xmm0 is now b. Let's recompute or save d.
    # Oops, we overwrote d. Let's redo.
    # Actually, let's keep d separate.
    # Let me redo the computation more carefully.

    # Let me start over with a cleaner approach.
    # d = |p_{i+1} - p_{i-1}|
    # Save d in xmm7 after computing
    # d_big = |p_{i+2} - p_{i-2}|
    # denom = max(d_big, 1e-99)
    # b = d / denom
    # z = d / (gamma * p_i)

    # Recompute d
    movsd   %xmm12, %xmm0
    subsd   %xmm8, %xmm0
    movapd  %xmm0, %xmm1
    andpd   0x8000000000000000(%rip), %xmm1
    xorpd   %xmm2, %xmm1         # Wait, I need to be careful with register reuse

    # Let me use a stack frame approach more carefully.
    # I'll just redo the whole computation properly.

    # Clear and recompute
    # d = |p_{i+1} - p_{i-1}|
    movsd   %xmm12, %xmm0        # p_{i+1}
    subsd   %xmm8, %xmm0         # p_{i+1} - p_{i-1}
    movapd  %xmm0, %xmm1
    andpd   0x8000000000000000(%rip), %xmm1
    xorpd   %xmm1, %xmm0         # d in xmm0

    # d_big = |p_{i+2} - p_{i-2}|
    movsd   %xmm13, %xmm1
    subsd   %xmm7, %xmm1
    movapd  %xmm1, %xmm2
    andpd   0x8000000000000000(%rip), %xmm2
    xorpd   %xmm2, %xmm1         # d_big in xmm1

    # denom = max(d_big, 1e-99)
    maxsd   -56(%rbp), %xmm1     # xmm1 = denom

    # b = d / denom
    movsd   %xmm0, %xmm2         # save d
    divsd   %xmm1, %xmm0         # b in xmm0

    # z = d / (gamma * p_i)
    movsd   %xmm10, %xmm1        # gamma
    mulsd   %xmm9, %xmm1         # gamma * p_i
    divsd   %xmm1, %xmm2         # z in xmm2 (d / (gamma*p_i))

    # Compare vx_{i+1} < vx_i
    # xmm14 = vx_{i+1}, xmm11 = vx_i
    comisd  %xmm11, %xmm14       # vx_{i+1} - vx_i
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
    # b is in xmm0
    movsd   -24(%rbp), %xmm1     # 0.85
    subsd   %xmm0, %xmm1         # 0.85 - b
    divsd   -32(%rbp), %xmm1     # (0.85 - b) / 0.10
    # Clamp to [0,1]
    maxsd   -8(%rbp), %xmm1      # max(0, x)
    minsd   -16(%rbp), %xmm1     # min(1, x)
    # xmm1 = clamped value

    # Compute (0.75 - z) / 0.50 capped at 1
    # z is in xmm2
    movsd   -40(%rbp), %xmm3     # 0.75
    subsd   %xmm2, %xmm3         # 0.75 - z
    divsd   -48(%rbp), %xmm3     # (0.75 - z) / 0.50
    # Cap at 1: min(1, x)
    minsd   -16(%rbp), %xmm3     # min(1, x)
    # xmm3 = capped value

    # flat[i] = max(clamped_value, capped_value)
    maxsd   %xmm3, %xmm1         # max(xmm1, xmm3)
    # Cap at 1 again
    minsd   -16(%rbp), %xmm1     # min(1, x)

    movsd   %xmm1, (%r14, %rcx, 8)
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lloop

.Ldone:
    popq    %r9
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening
