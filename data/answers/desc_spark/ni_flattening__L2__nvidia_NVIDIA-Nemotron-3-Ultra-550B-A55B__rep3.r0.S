.section .rodata
.align 32
const_eta:        .double 1e-99, 1e-99, 1e-99, 1e-99
const_zero:       .double 0.0, 0.0, 0.0, 0.0
const_one:        .double 1.0, 1.0, 1.0, 1.0
const_0_85:       .double 0.85, 0.85, 0.85, 0.85
const_0_75:       .double 0.75, 0.75, 0.75, 0.75
const_0_10:       .double 0.10, 0.10, 0.10, 0.10
const_0_50:       .double 0.50, 0.50, 0.50, 0.50
const_abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Save callee-saved registers we might use (none needed, but keep rbx, rbp, r12-r15 safe)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load constants into YMM registers
    vmovupd const_eta(%rip), %ymm8
    vmovupd const_zero(%rip), %ymm9
    vmovupd const_one(%rip), %ymm10
    vmovupd const_0_85(%rip), %ymm11
    vmovupd const_0_75(%rip), %ymm12
    vmovupd const_0_10(%rip), %ymm13
    vmovupd const_0_50(%rip), %ymm14
    vmovupd const_abs_mask(%rip), %ymm15

    # Check if n < 4
    cmpq    $4, %rdi
    jl      .L_scalar_loop

    # Vector loop setup
    # base_pressure = q + 144 (pressure of cell 0)
    leaq    144(%rsi), %r8        # base_pressure
    # base_u = q + 120 (x-velocity of cell 0)
    leaq    120(%rsi), %r9        # base_u
    # base_gamma = q + 152 (gamma of cell 0)
    leaq    152(%rsi), %r10       # base_gamma
    # flat_ptr = flat
    movq    %rdx, %r11            # flat_ptr
    # index = 0
    xorq    %rcx, %rcx
    # n_minus_4 = n - 4
    leaq    -4(%rdi), %r12        # n_minus_4

.L_vector_loop:
    # Load pressures
    vmovupd -112(%r8), %ymm0      # p_im2: cells i-2..i+1
    vmovupd -56(%r8), %ymm1       # p_im1: cells i-1..i+2
    vmovupd (%r8), %ymm2          # p_i:   cells i..i+3
    vmovupd 56(%r8), %ymm3        # p_ip1: cells i+1..i+4
    vmovupd 112(%r8), %ymm4       # p_ip2: cells i+2..i+5

    # Load velocities
    vmovupd (%r9), %ymm5          # u_i: cells i..i+3
    vmovupd 56(%r9), %ymm6        # u_ip1: cells i+1..i+4

    # Load gammas
    vmovupd (%r10), %ymm7         # gamma_i: cells i..i+3

    # Delta_p = |p_ip1 - p_im1|
    vsubpd  %ymm1, %ymm3, %ymm0   # reuse ymm0 for Delta_p
    vandpd  %ymm15, %ymm0, %ymm0  # absolute value

    # denom_b = |p_ip2 - p_im2|
    vsubpd  %ymm4, %ymm1, %ymm1   # reuse ymm1 for p_im2? Wait, ymm1 is p_im1. We need p_im2 in ymm4? Let's use ymm4 for p_ip2, ymm0 was p_im2 but overwritten.
    # We have p_im2 in ymm0 originally, but we overwrote ymm0 with Delta_p.
    # Need to reload or save p_im2. Let's use another register.
    # We have ymm4 = p_ip2, ymm1 = p_im1, ymm2 = p_i, ymm3 = p_ip1.
    # We lost p_im2. We should have saved it. Let's restructure: use ymm0 for p_im2, ymm1 for p_im1, ymm2 for p_i, ymm3 for p_ip1, ymm4 for p_ip2.
    # Then compute Delta_p in ymm5, denom_b in ymm6.
    # We have enough registers. Let's redo the loads with non-overlapping registers.

    # Actually, we can compute denom_b before overwriting ymm0 and ymm4.
    # But we already overwrote ymm0. Let's just reload p_im2 from memory? Better to use more registers.
    # We have ymm0-ymm15. We used ymm8-15 for constants. We have ymm0-7 free.
    # Let's assign:
    # ymm0 = p_im2
    # ymm1 = p_im1
    # ymm2 = p_i
    # ymm3 = p_ip1
    # ymm4 = p_ip2
    # ymm5 = u_i
    # ymm6 = u_ip1
    # ymm7 = gamma
    # Then use ymm0 for Delta_p? No, we need p_im2 later. So compute Delta_p in ymm8? But ymm8 is eta. We can overwrite constants after loading? Constants are in ymm8-15. We can overwrite them if we don't need them later? We need them throughout the loop. So keep constants in ymm8-15.
    # Use ymm0-7 for data, and use ymm8-15 for constants. For temporaries, we can use ymm0-7 after we no longer need the original data.
    # We need p_im2 and p_ip2 for denom_b. After computing denom_b, we don't need p_im2 and p_ip2.
    # We need p_im1 and p_ip1 for Delta_p. After Delta_p, we don't need them.
    # We need p_i and gamma for Z. After Z, we don't need them.
    # So we can reuse registers.

    # Let's recompute with proper register allocation in the loop body below.
    # We'll jump to a label that has the correct register usage.

    jmp     .L_vector_loop_body

.L_vector_loop_body:
    # Load data
    vmovupd -112(%r8), %ymm0      # p_im2
    vmovupd -56(%r8), %ymm1       # p_im1
    vmovupd (%r8), %ymm2          # p_i
    vmovupd 56(%r8), %ymm3        # p_ip1
    vmovupd 112(%r8), %ymm4       # p_ip2
    vmovupd (%r9), %ymm5          # u_i
    vmovupd 56(%r9), %ymm6        # u_ip1
    vmovupd (%r10), %ymm7         # gamma

    # Delta_p = |p_ip1 - p_im1|
    vsubpd  %ymm1, %ymm3, %ymm1   # ymm1 = p_ip1 - p_im1 (overwrite p_im1)
    vandpd  %ymm15, %ymm1, %ymm1  # ymm1 = |Delta_p|

    # denom_b = |p_ip2 - p_im2|
    vsubpd  %ymm0, %ymm4, %ymm0   # ymm0 = p_ip2 - p_im2 (overwrite p_im2)
    vandpd  %ymm15, %ymm0, %ymm0  # ymm0 = |denom_b|
    vmaxpd  %ymm8, %ymm0, %ymm0   # ymm0 = max(|denom_b|, eta)

    # b = Delta_p / denom_b
    vdivpd  %ymm0, %ymm1, %ymm1   # ymm1 = b (overwrite Delta_p)

    # a = (0.85 - b) / 0.10
    vsubpd  %ymm1, %ymm11, %ymm1  # ymm1 = 0.85 - b
    vdivpd  %ymm13, %ymm1, %ymm1  # ymm1 = a
    vmaxpd  %ymm9, %ymm1, %ymm1   # max(0, a)
    vminpd  %ymm10, %ymm1, %ymm1  # min(1, a) -> a in ymm1

    # Z = Delta_p / (gamma * p_i)  -- but we lost Delta_p! We have it originally in ymm1 before we computed b.
    # We need Delta_p again. We can recompute or save it.
    # Let's save Delta_p in ymm3 (p_ip1) after we compute Delta_p? But we need p_ip1? No, after Delta_p we don't need p_ip1 or p_im1.
    # So after computing Delta_p in ymm1, we can move it to ymm3 before computing b.
    # But we used ymm1 for Delta_p, then we did vdivpd %ymm0, %ymm1, %ymm1 -> ymm1 = b.
    # We lost Delta_p. So we need to keep Delta_p in another register.
    # Let's use ymm3 for Delta_p (since p_ip1 is in ymm3, we can overwrite it after Delta_p is computed).
    # Revised:
    # vsubpd %ymm1, %ymm3, %ymm3   # ymm3 = p_ip1 - p_im1
    # vandpd %ymm15, %ymm3, %ymm3  # ymm3 = Delta_p
    # Then compute denom_b in ymm0, b in ymm1, etc.
    # Then Z = ymm3 / (gamma * p_i)

    # Let's restart the loop body with correct register allocation.

    jmp .L_vector_loop_corrected

.L_vector_loop_corrected:
    # Load data
    vmovupd -112(%r8), %ymm0      # p_im2
    vmovupd -56(%r8), %ymm1       # p_im1
    vmovupd (%r8), %ymm2          # p_i
    vmovupd 56(%r8), %ymm3        # p_ip1
    vmovupd 112(%r8), %ymm4       # p_ip2
    vmovupd (%r9), %ymm5          # u_i
    vmovupd 56(%r9), %ymm6        # u_ip1
    vmovupd (%r10), %ymm7         # gamma

    # Delta_p = |p_ip1 - p_im1| -> store in ymm3 (overwrite p_ip1)
    vsubpd  %ymm1, %ymm3, %ymm3   # ymm3 = p_ip1 - p_im1
    vandpd  %ymm15, %ymm3, %ymm3  # ymm3 = Delta_p

    # denom_b = |p_ip2 - p_im2| -> store in ymm0 (overwrite p_im2)
    vsubpd  %ymm0, %ymm4, %ymm0   # ymm0 = p_ip2 - p_im2
    vandpd  %ymm15, %ymm0, %ymm0  # ymm0 = |denom_b|
    vmaxpd  %ymm8, %ymm0, %ymm0   # ymm0 = max(|denom_b|, eta)

    # b = Delta_p / denom_b -> store in ymm1 (overwrite p_im1)
    vdivpd  %ymm0, %ymm3, %ymm1   # ymm1 = b

    # a = (0.85 - b) / 0.10 -> store in ymm1
    vsubpd  %ymm1, %ymm11, %ymm1  # ymm1 = 0.85 - b
    vdivpd  %ymm13, %ymm1, %ymm1  # ymm1 = a
    vmaxpd  %ymm9, %ymm1, %ymm1   # max(0, a)
    vminpd  %ymm10, %ymm1, %ymm1  # min(1, a) -> a in ymm1

    # Z = Delta_p / (gamma * p_i) -> store in ymm0 (free)
    vmulpd  %ymm2, %ymm7, %ymm0   # ymm0 = gamma * p_i
    vdivpd  %ymm0, %ymm3, %ymm0   # ymm0 = Z

    # f_temp = (0.75 - Z) / 0.50 -> store in ymm0
    vsubpd  %ymm0, %ymm12, %ymm0  # ymm0 = 0.75 - Z
    vdivpd  %ymm14, %ymm0, %ymm0  # ymm0 = f_temp
    vminpd  %ymm10, %ymm0, %ymm0  # min(1, f_temp) -> f_temp in ymm0

    # f = max(a, f_temp) -> store in ymm1
    vmaxpd  %ymm0, %ymm1, %ymm1   # ymm1 = f

    # condition: u_ip1 < u_i
    vcmpltpd %ymm5, %ymm6, %ymm0  # ymm0 = mask (u_ip1 < u_i)
    # result = blend(f, 1.0, cond) -> if cond true use f, else 1.0
    vblendvpd %ymm0, %ymm10, %ymm1, %ymm1  # ymm1 = result (using ymm10 as const_one, ymm1 as f, ymm0 as mask)

    # store result
    vmovupd %ymm1, (%r11)

    # advance pointers
    addq    $224, %r8       # base_pressure += 4*56
    addq    $224, %r9       # base_u += 224
    addq    $224, %r10      # base_gamma += 224
    addq    $32, %r11       # flat_ptr += 4*8
    addq    $4, %rcx        # index += 4

    cmpq    %rcx, %r12      # compare index with n-4
    jge     .L_vector_loop_corrected

    # Scalar loop for remaining elements
.L_scalar_loop:
    cmpq    %rcx, %rdi
    jle     .L_done

    # Scalar computation for cell i = rcx
    # We'll use xmm registers for scalar doubles.
    # Compute base address for cell rcx: q + 56*(rcx+2) = q + 56*rcx + 112
    leaq    (%rsi,%rcx,8), %rax      # q + 8*rcx
    leaq    112(%rax), %rax          # q + 8*rcx + 112 = base address of cell rcx (in bytes)

    # Load p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}
    # pressure offset = 32 bytes from cell base
    movsd   -80(%rax), %xmm0         # p_im2 (cell rcx-2)
    movsd   -24(%rax), %xmm1         # p_im1 (cell rcx-1)
    movsd   32(%rax), %xmm2          # p_i
    movsd   88(%rax), %xmm3          # p_ip1 (cell rcx+1)
    movsd   144(%rax), %xmm4         # p_ip2 (cell rcx+2)

    # Delta_p = |p_ip1 - p_im1|
    subsd   %xmm1, %xmm3
    andpd   %xmm15, %xmm3            # use abs_mask (lower 64 bits)
    movsd   %xmm3, %xmm5             # save Delta_p in xmm5

    # denom_b = |p_ip2 - p_im2|
    subsd   %xmm0, %xmm4
    andpd   %xmm15, %xmm4
    maxsd   %xmm8, %xmm4             # max(denom_b, eta)

    # b = Delta_p / denom_b
    divsd   %xmm4, %xmm5             # xmm5 = b

    # a = (0.85 - b) / 0.10
    movsd   %xmm11, %xmm0            # 0.85
    subsd   %xmm5, %xmm0
    divsd   %xmm13, %xmm0            # /0.10
    maxsd   %xmm9, %xmm0             # max(0, a)
    minsd   %xmm10, %xmm0            # min(1, a) -> a in xmm0

    # Z = Delta_p / (gamma * p_i)
    # load gamma (offset 40) and p_i (already in xmm2)
    movsd   40(%rax), %xmm4          # gamma
    mulsd   %xmm2, %xmm4             # gamma * p_i
    movsd   %xmm5, %xmm2             # Delta_p (saved in xmm5)
    divsd   %xmm4, %xmm2             # Z in xmm2

    # f_temp = (0.75 - Z) / 0.50
    movsd   %xmm12, %xmm3            # 0.75
    subsd   %xmm2, %xmm3
    divsd   %xmm14, %xmm3            # /0.50
    minsd   %xmm10, %xmm3            # min(1, f_temp) -> f_temp in xmm3

    # f = max(a, f_temp)
    maxsd   %xmm3, %xmm0             # f in xmm0

    # condition: u_{i+1} < u_i
    # u offset = 8 bytes
    movsd   8(%rax), %xmm4           # u_i
    movsd   64(%rax), %xmm2          # u_{i+1} (cell rcx+1 base + 8 = 56+8=64)
    ucomisd %xmm4, %xmm2             # compare u_{i+1} < u_i
    jb      .L_store_f               # if u_{i+1} < u_i, use f
    movsd   %xmm10, %xmm0            # else f = 1.0

.L_store_f:
    movsd   %xmm0, (%rdx,%rcx,8)     # flat[rcx] = f

    incq    %rcx
    jmp     .L_scalar_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size ni_flattening, .-ni_flattening
