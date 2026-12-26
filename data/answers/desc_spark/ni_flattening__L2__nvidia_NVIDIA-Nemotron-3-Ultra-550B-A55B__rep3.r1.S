.section .rodata
.align 32
.Leta:          .double 1e-99
.Lzero:         .double 0.0
.Lone:          .double 1.0
.L0_85:         .double 0.85
.L0_75:         .double 0.75
.L0_10:         .double 0.10
.L0_50:         .double 0.50
.Labs_mask:     .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Save callee-saved registers we modify: rbx, rbp, r12, r13
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # Load constants into YMM registers
    vmovupd .Leta(%rip), %ymm8
    vmovupd .Lzero(%rip), %ymm9
    vmovupd .Lone(%rip), %ymm10
    vmovupd .L0_85(%rip), %ymm11
    vmovupd .L0_75(%rip), %ymm12
    vmovupd .L0_10(%rip), %ymm13
    vmovupd .L0_50(%rip), %ymm14
    vmovupd .Labs_mask(%rip), %ymm15

    # Check if n < 4
    cmpq    $4, %rdi
    jl      .L_scalar_loop

    # Vector loop setup
    leaq    144(%rsi), %r8        # base_pressure = q + 144 (pressure of cell 0)
    leaq    120(%rsi), %r9        # base_u = q + 120 (x-velocity of cell 0)
    leaq    152(%rsi), %r10       # base_gamma = q + 152 (gamma of cell 0)
    movq    %rdx, %r11            # flat_ptr
    xorq    %rcx, %rcx            # i = 0
    movq    %rdi, %r12
    subq    $4, %r12              # r12 = n - 4

.L_vector_loop:
    # Load pressures for cells i-2 .. i+5 (8 cells, but we need 5 vectors of 4)
    vmovupd -112(%r8), %ymm0      # p_im2: cells i-2, i-1, i, i+1
    vmovupd -56(%r8), %ymm1       # p_im1: cells i-1, i, i+1, i+2
    vmovupd (%r8), %ymm2          # p_i:   cells i, i+1, i+2, i+3
    vmovupd 56(%r8), %ymm3        # p_ip1: cells i+1, i+2, i+3, i+4
    vmovupd 112(%r8), %ymm4       # p_ip2: cells i+2, i+3, i+4, i+5

    # Load velocities and gamma
    vmovupd (%r9), %ymm5          # u_i: cells i, i+1, i+2, i+3
    vmovupd 56(%r9), %ymm6        # u_ip1: cells i+1, i+2, i+3, i+4
    vmovupd (%r10), %ymm7         # gamma_i: cells i, i+1, i+2, i+3

    # Delta_p = |p_ip1 - p_im1| -> store in ymm3 (overwrite p_ip1)
    vsubpd  %ymm1, %ymm3, %ymm3
    vandpd  %ymm15, %ymm3, %ymm3

    # denom_b = |p_ip2 - p_im2| -> store in ymm0 (overwrite p_im2)
    vsubpd  %ymm0, %ymm4, %ymm0
    vandpd  %ymm15, %ymm0, %ymm0
    vmaxpd  %ymm8, %ymm0, %ymm0   # max(|denom_b|, eta)

    # b = Delta_p / denom_b -> store in ymm1 (overwrite p_im1)
    vdivpd  %ymm0, %ymm3, %ymm1

    # a = clamp((0.85 - b) / 0.10, 0, 1) -> store in ymm1
    vsubpd  %ymm1, %ymm11, %ymm1
    vdivpd  %ymm13, %ymm1, %ymm1
    vmaxpd  %ymm9, %ymm1, %ymm1
    vminpd  %ymm10, %ymm1, %ymm1

    # Z = Delta_p / (gamma * p_i) -> store in ymm0 (free)
    vmulpd  %ymm2, %ymm7, %ymm0
    vdivpd  %ymm0, %ymm3, %ymm0

    # f_temp = min(1, (0.75 - Z) / 0.50) -> store in ymm0
    vsubpd  %ymm0, %ymm12, %ymm0
    vdivpd  %ymm14, %ymm0, %ymm0
    vminpd  %ymm10, %ymm0, %ymm0

    # f = max(a, f_temp) -> store in ymm1
    vmaxpd  %ymm0, %ymm1, %ymm1

    # condition: u_ip1 < u_i
    vcmpltpd %ymm5, %ymm6, %ymm0  # ymm0 = mask (u_ip1 < u_i)
    # blend: if mask use f (ymm1), else use 1.0 (ymm10)
    vblendvpd %ymm0, %ymm10, %ymm1, %ymm1

    # store result
    vmovupd %ymm1, (%r11)

    # advance pointers
    addq    $224, %r8       # base_pressure += 4*56
    addq    $224, %r9       # base_u += 224
    addq    $224, %r10      # base_gamma += 224
    addq    $32, %r11       # flat_ptr += 4*8
    addq    $4, %rcx        # i += 4

    cmpq    %rcx, %r12
    jge     .L_vector_loop

    # Scalar loop for remaining elements
.L_scalar_loop:
    cmpq    %rcx, %rdi
    jle     .L_done

    # Compute base address for cell i = rcx: q + 56*(rcx+2) = q + 56*rcx + 112
    movq    %rcx, %rax
    imulq   $56, %rax
    leaq    112(%rsi, %rax), %r13   # r13 = base

    # Load pressures
    movsd   -80(%r13), %xmm0        # p_im2
    movsd   -24(%r13), %xmm1        # p_im1
    movsd   32(%r13), %xmm2         # p_i
    movsd   88(%r13), %xmm3         # p_ip1
    movsd   144(%r13), %xmm4        # p_ip2

    # Delta_p = |p_ip1 - p_im1|
    subsd   %xmm1, %xmm3
    andpd   .Labs_mask(%rip), %xmm3
    movsd   %xmm3, %xmm5            # Delta_p in xmm5

    # denom_b = |p_ip2 - p_im2|
    subsd   %xmm0, %xmm4
    andpd   .Labs_mask(%rip), %xmm4
    maxsd   .Leta(%rip), %xmm4

    # b = Delta_p / denom_b
    divsd   %xmm4, %xmm5            # xmm5 = b

    # a = clamp((0.85 - b) / 0.10, 0, 1)
    movsd   .L0_85(%rip), %xmm0
    subsd   %xmm5, %xmm0
    divsd   .L0_10(%rip), %xmm0
    maxsd   .Lzero(%rip), %xmm0
    minsd   .Lone(%rip), %xmm0      # a in xmm0

    # Z = Delta_p / (gamma * p_i)
    movsd   40(%r13), %xmm4         # gamma
    mulsd   %xmm2, %xmm4            # gamma * p_i
    movsd   %xmm5, %xmm2            # Delta_p
    divsd   %xmm4, %xmm2            # Z in xmm2

    # f_temp = min(1, (0.75 - Z) / 0.50)
    movsd   .L0_75(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .L0_50(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3      # f_temp in xmm3

    # f = max(a, f_temp)
    maxsd   %xmm3, %xmm0            # f in xmm0

    # condition: u_{i+1} < u_i
    movsd   8(%r13), %xmm4          # u_i
    movsd   64(%r13), %xmm2         # u_{i+1}
    ucomisd %xmm2, %xmm4            # compare u_{i+1} < u_i
    jb      .L_store_f
    movsd   .Lone(%rip), %xmm0      # else f = 1.0

.L_store_f:
    movsd   %xmm0, (%rdx, %rcx, 8)  # flat[i] = f

    incq    %rcx
    jmp     .L_scalar_loop

.L_done:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size ni_flattening, .-ni_flattening
