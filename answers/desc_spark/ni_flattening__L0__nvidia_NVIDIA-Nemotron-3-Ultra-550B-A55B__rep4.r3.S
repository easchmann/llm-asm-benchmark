.code64

.section .rodata
.align 32
c0_85:      .double 0.85
c0_10:      .double 0.10
c0_75:      .double 0.75
c0_50:      .double 0.50
c1_0:       .double 1.0
c1e_99:     .double 1e-99
c0_0:       .double 0.0
abs_mask:   .quad   0x7fffffffffffffff

.section .text
.align 16
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Load constants into xmm registers
    vmovsd  c0_85(%rip), %xmm0        # 0.85
    vmovsd  c0_10(%rip), %xmm1        # 0.10
    vmovsd  c0_75(%rip), %xmm2        # 0.75
    vmovsd  c0_50(%rip), %xmm3        # 0.50
    vmovsd  c1_0(%rip),  %xmm4        # 1.0
    vmovsd  c1e_99(%rip), %xmm5       # 1e-99
    vmovsd  c0_0(%rip),  %xmm6        # 0.0
    vmovq   abs_mask(%rip), %xmm13    # absolute value mask (low 64 bits)

    # Loop setup
    movq    %rdi, %rcx                # rcx = n
    shrq    $2, %rcx                  # rcx = n / 4 (number of 4-cell iterations)
    xorq    %r8, %r8                  # r8 = 7*i (offset in doubles)
    xorq    %r9, %r9                  # r9 = i (cell index)
    testq   %rcx, %rcx
    jz      .cleanup

.align 16
.loop4:
    # Process 4 cells: i, i+1, i+2, i+3
    # Base addresses: q_base = rsi + r8*8, flat_base = rdx + r9*8

    # --- Cell 0 (k=0) ---
    vmovsd  32(%rsi,%r8,8), %xmm7     # p_m2
    vmovsd  88(%rsi,%r8,8), %xmm8     # p_m1
    vmovsd  200(%rsi,%r8,8), %xmm9    # p_p1
    vmovsd  256(%rsi,%r8,8), %xmm10   # p_p2
    vsubsd  %xmm8, %xmm9, %xmm11      # dp = p_p1 - p_m1
    vsubsd  %xmm7, %xmm10, %xmm12     # dp2 = p_p2 - p_m2
    vandpd  %xmm13, %xmm11, %xmm11    # |dp|
    vandpd  %xmm13, %xmm12, %xmm12    # |dp2|
    vmaxsd  %xmm5, %xmm12, %xmm12     # max(dp2, 1e-99)
    vdivsd  %xmm12, %xmm11, %xmm11    # b = dp / dp2
    vmovsd  152(%rsi,%r8,8), %xmm14   # gamma
    vmovsd  144(%rsi,%r8,8), %xmm15   # pres
    vmulsd  %xmm15, %xmm14, %xmm12    # gamma * pres
    vdivsd  %xmm12, %xmm11, %xmm12    # z = dp / (gamma*pres)
    vsubsd  %xmm11, %xmm0, %xmm11     # 0.85 - b
    vdivsd  %xmm1, %xmm11, %xmm11     # a = (0.85 - b)/0.10
    vmaxsd  %xmm6, %xmm11, %xmm11     # max(a, 0)
    vminsd  %xmm4, %xmm11, %xmm11     # min(a, 1)
    vmovsd  120(%rsi,%r8,8), %xmm14   # velx
    vmovsd  176(%rsi,%r8,8), %xmm15   # velxp1
    vcmpltpd %xmm14, %xmm15, %xmm7    # mask = (velxp1 < velx) in low 64 bits
    vsubsd  %xmm12, %xmm2, %xmm15     # 0.75 - z
    vdivsd  %xmm3, %xmm15, %xmm15     # fz = (0.75 - z)/0.50
    vminsd  %xmm4, %xmm15, %xmm15     # min(fz, 1)
    vmaxsd  %xmm15, %xmm11, %xmm15    # max(a, fz)
    # Blend: if mask then max(a,fz) else 1.0
    vandpd  %xmm7, %xmm15, %xmm15     # xmm15 = max_a_fz & mask
    vandnpd %xmm7, %xmm4, %xmm7       # xmm7 = ~mask & 1.0
    vorpd   %xmm7, %xmm15, %xmm15     # xmm15 = blended
    vmovsd  %xmm15, 0(%rdx,%r9,8)     # flat[i] = f

    # --- Cell 1 (k=1) ---
    vmovsd  88(%rsi,%r8,8), %xmm7     # p_m2
    vmovsd  144(%rsi,%r8,8), %xmm8    # p_m1
    vmovsd  256(%rsi,%r8,8), %xmm9    # p_p1
    vmovsd  312(%rsi,%r8,8), %xmm10   # p_p2
    vsubsd  %xmm8, %xmm9, %xmm11
    vsubsd  %xmm7, %xmm10, %xmm12
    vandpd  %xmm13, %xmm11, %xmm11
    vandpd  %xmm13, %xmm12, %xmm12
    vmaxsd  %xmm5, %xmm12, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm11
    vmovsd  208(%rsi,%r8,8), %xmm14   # gamma
    vmovsd  200(%rsi,%r8,8), %xmm15   # pres
    vmulsd  %xmm15, %xmm14, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vsubsd  %xmm11, %xmm0, %xmm11
    vdivsd  %xmm1, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11
    vminsd  %xmm4, %xmm11, %xmm11
    vmovsd  176(%rsi,%r8,8), %xmm14   # velx
    vmovsd  232(%rsi,%r8,8), %xmm15   # velxp1
    vcmpltpd %xmm14, %xmm15, %xmm7    # mask = (velxp1 < velx)
    vsubsd  %xmm12, %xmm2, %xmm15
    vdivsd  %xmm3, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15
    vmaxsd  %xmm15, %xmm11, %xmm15
    vandpd  %xmm7, %xmm15, %xmm15
    vandnpd %xmm7, %xmm4, %xmm7
    vorpd   %xmm7, %xmm15, %xmm15
    vmovsd  %xmm15, 8(%rdx,%r9,8)     # flat[i+1]

    # --- Cell 2 (k=2) ---
    vmovsd  144(%rsi,%r8,8), %xmm7    # p_m2
    vmovsd  200(%rsi,%r8,8), %xmm8    # p_m1
    vmovsd  312(%rsi,%r8,8), %xmm9    # p_p1
    vmovsd  368(%rsi,%r8,8), %xmm10   # p_p2
    vsubsd  %xmm8, %xmm9, %xmm11
    vsubsd  %xmm7, %xmm10, %xmm12
    vandpd  %xmm13, %xmm11, %xmm11
    vandpd  %xmm13, %xmm12, %xmm12
    vmaxsd  %xmm5, %xmm12, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm11
    vmovsd  264(%rsi,%r8,8), %xmm14   # gamma
    vmovsd  256(%rsi,%r8,8), %xmm15   # pres
    vmulsd  %xmm15, %xmm14, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vsubsd  %xmm11, %xmm0, %xmm11
    vdivsd  %xmm1, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11
    vminsd  %xmm4, %xmm11, %xmm11
    vmovsd  232(%rsi,%r8,8), %xmm14   # velx
    vmovsd  288(%rsi,%r8,8), %xmm15   # velxp1
    vcmpltpd %xmm14, %xmm15, %xmm7    # mask = (velxp1 < velx)
    vsubsd  %xmm12, %xmm2, %xmm15
    vdivsd  %xmm3, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15
    vmaxsd  %xmm15, %xmm11, %xmm15
    vandpd  %xmm7, %xmm15, %xmm15
    vandnpd %xmm7, %xmm4, %xmm7
    vorpd   %xmm7, %xmm15, %xmm15
    vmovsd  %xmm15, 16(%rdx,%r9,8)    # flat[i+2]

    # --- Cell 3 (k=3) ---
    vmovsd  200(%rsi,%r8,8), %xmm7    # p_m2
    vmovsd  256(%rsi,%r8,8), %xmm8    # p_m1
    vmovsd  368(%rsi,%r8,8), %xmm9    # p_p1
    vmovsd  424(%rsi,%r8,8), %xmm10   # p_p2
    vsubsd  %xmm8, %xmm9, %xmm11
    vsubsd  %xmm7, %xmm10, %xmm12
    vandpd  %xmm13, %xmm11, %xmm11
    vandpd  %xmm13, %xmm12, %xmm12
    vmaxsd  %xmm5, %xmm12, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm11
    vmovsd  320(%rsi,%r8,8), %xmm14   # gamma
    vmovsd  312(%rsi,%r8,8), %xmm15   # pres
    vmulsd  %xmm15, %xmm14, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vsubsd  %xmm11, %xmm0, %xmm11
    vdivsd  %xmm1, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11
    vminsd  %xmm4, %xmm11, %xmm11
    vmovsd  288(%rsi,%r8,8), %xmm14   # velx
    vmovsd  344(%rsi,%r8,8), %xmm15   # velxp1
    vcmpltpd %xmm14, %xmm15, %xmm7    # mask = (velxp1 < velx)
    vsubsd  %xmm12, %xmm2, %xmm15
    vdivsd  %xmm3, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15
    vmaxsd  %xmm15, %xmm11, %xmm15
    vandpd  %xmm7, %xmm15, %xmm15
    vandnpd %xmm7, %xmm4, %xmm7
    vorpd   %xmm7, %xmm15, %xmm15
    vmovsd  %xmm15, 24(%rdx,%r9,8)    # flat[i+3]

    # Advance to next group of 4 cells
    addq    $28, %r8                  # 7*4 = 28 doubles
    addq    $4, %r9                   # 4 cells
    decq    %rcx
    jnz     .loop4

.cleanup:
    # Handle remaining 0-3 cells
    movq    %rdi, %rcx
    andq    $3, %rcx                  # rcx = n % 4
    testq   %rcx, %rcx
    jz      .done

.align 16
.process_cell:
    # Single cell at current r8, r9
    vmovsd  32(%rsi,%r8,8), %xmm7
    vmovsd  88(%rsi,%r8,8), %xmm8
    vmovsd  200(%rsi,%r8,8), %xmm9
    vmovsd  256(%rsi,%r8,8), %xmm10
    vsubsd  %xmm8, %xmm9, %xmm11
    vsubsd  %xmm7, %xmm10, %xmm12
    vandpd  %xmm13, %xmm11, %xmm11
    vandpd  %xmm13, %xmm12, %xmm12
    vmaxsd  %xmm5, %xmm12, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm11
    vmovsd  152(%rsi,%r8,8), %xmm14
    vmovsd  144(%rsi,%r8,8), %xmm15
    vmulsd  %xmm15, %xmm14, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vsubsd  %xmm11, %xmm0, %xmm11
    vdivsd  %xmm1, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11
    vminsd  %xmm4, %xmm11, %xmm11
    vmovsd  120(%rsi,%r8,8), %xmm14
    vmovsd  176(%rsi,%r8,8), %xmm15
    vcmpltpd %xmm14, %xmm15, %xmm7    # mask = (velxp1 < velx)
    vsubsd  %xmm12, %xmm2, %xmm15
    vdivsd  %xmm3, %xmm15, %xmm15
    vminsd  %xmm4, %xmm15, %xmm15
    vmaxsd  %xmm15, %xmm11, %xmm15
    vandpd  %xmm7, %xmm15, %xmm15
    vandnpd %xmm7, %xmm4, %xmm7
    vorpd   %xmm7, %xmm15, %xmm15
    vmovsd  %xmm15, 0(%rdx,%r9,8)

    addq    $7, %r8
    incq    %r9
    decq    %rcx
    jnz     .process_cell

.done:
    ret

.size ni_flattening, .-ni_flattening
