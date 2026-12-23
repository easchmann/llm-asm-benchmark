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

    # Load constants into memory-safe locations via stack
    # We'll use stack slots for constants
    # -8:  0.0
    # -16: 1.0
    # -24: 0.85
    # -32: 0.10
    # -40: 0.75
    # -48: 0.50
    # -56: 1e-99
    # -64: sign mask bits (as qword)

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
    movq    .LC7(%rip), %xmm15
    # xmm15 now has 0x8000000000000000 in both 64-bit halves

    # Loop
    movq    %r12, %rax
    cmpq    $0, %rax
    jle     .Ldone

    xorl    %ecx, %ecx          # i = 0

.Lloop:
    # i is in ecx
    movq    %rcx, %rax
    # Compute base = r13 + 7*i*8 = r13 + 56*i
    # Actually q[7*(i+2)+v], so base offset for cell i's first field (density) is 7*(i+2)*8 = 56*(i+2)
    # But we can compute relative to q: offset of cell (i+k) = 7*(i+k+2)*8 = 56*(i+k+2)
    # Let's define: base_i = 56*(i+2) = 56*i + 112
    # Then:
    #   p_{i-2} is at cell i-2: base = 56*(i-2+2) = 56*i, field index 4 (pressure) => offset 32
    #   p_{i-1} is at cell i-1: base = 56*(i-1+2) = 56*(i+1) = 56*i+56, field 4 => 56*i+56+32 = 56*i+88
    #   p_i     is at cell i:   base = 56*(i+2) = 56*i+112, field 4 => 56*i+112+32 = 56*i+144
    #   gamma_i is at cell i:   base = 56*i+112, field 5 => 56*i+112+40 = 56*i+152
    #   vx_i    is at cell i:   base = 56*i+112, field 1 => 56*i+112+8 = 56*i+120
    #   p_{i+1} is at cell i+1: base = 56*(i+1+2) = 56*(i+3) = 56*i+168, field 4 => 56*i+168+32 = 56*i+200
    #   vx_{i+1} is at cell i+1: base = 56*i+168, field 1 => 56*i+168+8 = 56*i+176
    #   p_{i+2} is at cell i+2: base = 56*(i+2+2) = 56*(i+4) = 56*i+224, field 4 => 56*i+224+32 = 56*i+256

    # So all offsets are from q (r13) as: 56*i + constant
    # We can compute 56*i and add to r13
    imulq   $56, %rcx, %rax     # rax = 56*i
    leaq    (%r13, %rax), %rbx  # rbx = q + 56*i

    # Now load all needed values
    movsd   32(%rbx), %xmm7      # p_{i-2} = q[7*(i+2)+4 - 14] ... wait, let me recheck

    # Actually, let's be more careful:
    # q[7*(cell+2)+field]
    # For cell = i-2: index = 7*(i-2+2)+4 = 7*i+4, byte offset = (7*i+4)*8 = 56*i+32
    # For cell = i-1: index = 7*(i-1+2)+4 = 7*(i+1)+4 = 7i+7+4 = 7i+11, byte offset = 56*i+88
    # For cell = i:   index = 7*(i+2)+4 = 7i+14+4 = 7i+18, byte offset = 56*i+144
    # For cell = i:   gamma: index = 7*(i+2)+5 = 7i+19, byte offset = 56*i+152
    # For cell = i:   vx:    index = 7*(i+2)+1 = 7i+15, byte offset = 56*i+120
    # For cell = i+1: p:     index = 7*(i+1+2)+4 = 7*(i+3)+4 = 7i+21+4 = 7i+25, byte offset = 56*i+200
    # For cell = i+1: vx:    index = 7*(i+3)+1 = 7i+22, byte offset = 56*i+176
    # For cell = i+2: p:     index = 7*(i+2+2)+4 = 7*(i+4)+4 = 7i+28+4 = 7i+32, byte offset = 56*i+256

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

.Ldone:
    popq    %r9
    popq    %rbx
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening
