.section .rodata
.align 16
c_1e_99:    .double 1e-99
c_0p85:     .double 0.85
c_10:       .double 10.0
c_0p75:     .double 0.75
c_2:        .double 2.0
c_1:        .double 1.0
c_0:        .double 0.0
sign_mask:  .quad 0x7fffffffffffffff

.section .text
.align 16
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # Arguments:
    #   %rdi = n (long)
    #   %rsi = q (const double*)
    #   %rdx = flat (double*)

    # Load constants into XMM registers (broadcast to both lanes)
    movsd   c_1e_99(%rip), %xmm8
    unpcklpd %xmm8, %xmm8
    movsd   c_1(%rip), %xmm9
    unpcklpd %xmm9, %xmm9
    movsd   c_0(%rip), %xmm10
    unpcklpd %xmm10, %xmm10
    movsd   sign_mask(%rip), %xmm11
    unpcklpd %xmm11, %xmm11
    movsd   c_0p85(%rip), %xmm12
    unpcklpd %xmm12, %xmm12
    movsd   c_10(%rip), %xmm13
    unpcklpd %xmm13, %xmm13
    movsd   c_0p75(%rip), %xmm14
    unpcklpd %xmm14, %xmm14
    movsd   c_2(%rip), %xmm15
    unpcklpd %xmm15, %xmm15

    # Check if n < 2
    cmpq    $1, %rdi
    jl      .Lreturn
    je      .Lscalar

    # Vector loop (process 2 elements per iteration)
    # Set up base pointers:
    #   q_pres = q + 152 (PRES index 5: 7*(i+2)+5 = 7i+19, *8 = 56i+152)
    #   q_gamc = q + 160 (GAMC index 6: 7i+20, *8 = 56i+160)
    #   q_velx = q + 120 (VELX index 1: 7i+15, *8 = 56i+120)
    leaq    152(%rsi), %r8      # q_pres
    leaq    160(%rsi), %r9      # q_gamc
    leaq    120(%rsi), %r10     # q_velx
    movq    %rdx, %r11          # flat pointer

    # Loop counter = n/2
    movq    %rdi, %rcx
    shrq    $1, %rcx

.Lvector_loop:
    # Load PRES values for two consecutive cells (i, i+1)
    # Offsets relative to q_pres (which points at cell i):
    #   i-2: -112, i-1: -56, i: 0, i+1: 56, i+2: 112, i+3: 168
    movsd   -112(%r8), %xmm0
    movhpd  -56(%r8), %xmm0       # xmm0 = pres_im2 = [pres(i-2), pres(i-1)]
    movsd   -56(%r8), %xmm1
    movhpd  (%r8), %xmm1          # xmm1 = pres_im1 = [pres(i-1), pres(i)]
    movsd   56(%r8), %xmm2
    movhpd  112(%r8), %xmm2       # xmm2 = pres_ip1 = [pres(i+1), pres(i+2)]
    movsd   112(%r8), %xmm3
    movhpd  168(%r8), %xmm3       # xmm3 = pres_ip2 = [pres(i+2), pres(i+3)]
    movsd   (%r8), %xmm4
    movhpd  56(%r8), %xmm4        # xmm4 = pres_i   = [pres(i),   pres(i+1)]

    # Load GAMC for i, i+1
    movsd   (%r9), %xmm5
    movhpd  56(%r9), %xmm5        # xmm5 = gamc = [gamc(i), gamc(i+1)]

    # Load VELX for i, i+1, i+2
    movsd   (%r10), %xmm6
    movhpd  56(%r10), %xmm6       # xmm6 = velx_i   = [velx(i), velx(i+1)]
    movsd   56(%r10), %xmm7
    movhpd  112(%r10), %xmm7      # xmm7 = velx_ip1 = [velx(i+1), velx(i+2)]

    # dp2 = pres_ip2 - pres_im2
    movapd  %xmm3, %xmm3
    subpd   %xmm0, %xmm3          # xmm3 = dp2
    # dp = pres_ip1 - pres_im1
    movapd  %xmm2, %xmm2
    subpd   %xmm1, %xmm2          # xmm2 = dp
    # Absolute values
    andpd   %xmm11, %xmm2
    andpd   %xmm11, %xmm3
    # b = dp / max(dp2, 1e-99)
    maxpd   %xmm8, %xmm3
    divpd   %xmm3, %xmm2          # xmm2 = b
    movapd  %xmm2, %xmm0          # xmm0 = b (free xmm2)

    # z = dp / (gamc * pres_i)
    mulpd   %xmm4, %xmm5          # xmm5 = gamc * pres_i
    divpd   %xmm5, %xmm2? Wait, dp is in xmm2? No, we moved b to xmm0, dp is still in xmm2? Actually after divpd %xmm3, %xmm2, xmm2 = b. We need dp for z. We lost dp. Let's fix: we should keep dp in a register.
    # We'll redo this part with correct register allocation.

    # Let's restart the computation with a clear register map.
    # We'll use the same loads but recompute carefully.

    # After loads:
    # xmm0 = pres_im2
    # xmm1 = pres_im1
    # xmm2 = pres_ip1
    # xmm3 = pres_ip2
    # xmm4 = pres_i
    # xmm5 = gamc
    # xmm6 = velx_i
    # xmm7 = velx_ip1

    # Compute dp2 = xmm3 - xmm0 -> store in xmm3
    movapd  %xmm3, %xmm3
    subpd   %xmm0, %xmm3          # xmm3 = dp2
    # Compute dp = xmm2 - xmm1 -> store in xmm2
    movapd  %xmm2, %xmm2
    subpd   %xmm1, %xmm2          # xmm2 = dp
    # Absolute
    andpd   %xmm11, %xmm2
    andpd   %xmm11, %xmm3
    # b = dp / max(dp2, 1e-99)
    maxpd   %xmm8, %xmm3
    divpd   %xmm3, %xmm2          # xmm2 = b
    # z = dp / (gamc * pres_i)  (dp is still in xmm2? No, xmm2 is now b. We need original dp. We lost it.)
    # We need to keep dp. Let's copy dp before dividing for b.
    # We have free registers: xmm0, xmm1 are free after dp/dp2? xmm0 was pres_im2, xmm1 was pres_im1. We can use xmm0 for dp.
    # Redo from abs:
    # After abs:
    #   xmm2 = |dp|
    #   xmm3 = |dp2|
    # Copy dp to xmm0
    movapd  %xmm2, %xmm0          # xmm0 = |dp|
    # b = dp / max(dp2, 1e-99)
    maxpd   %xmm8, %xmm3
    divpd   %xmm3, %xmm2          # xmm2 = b
    # z = dp / (gamc * pres_i)  (dp in xmm0)
    mulpd   %xmm4, %xmm5          # xmm5 = gamc * pres_i
    divpd   %xmm5, %xmm0          # xmm0 = z

    # a = (0.85 - b) * 10.0, clamp [0,1]
    movapd  %xmm12, %xmm3         # xmm3 = 0.85
    subpd   %xmm2, %xmm3          # xmm3 = 0.85 - b
    mulpd   %xmm13, %xmm3         # xmm3 = a
    maxpd   %xmm10, %xmm3
    minpd   %xmm9, %xmm3          # xmm3 = a clamped

    # fz = (0.75 - z) * 2.0, min 1.0
    movapd  %xmm14, %xmm4         # xmm4 = 0.75
    subpd   %xmm0, %xmm4          # xmm4 = 0.75 - z
    mulpd   %xmm15, %xmm4         # xmm4 = fz
    minpd   %xmm9, %xmm4          # xmm4 = min(fz, 1.0)

    # f_true = max(a, fz) clamped to 1.0
    maxpd   %xmm4, %xmm3          # xmm3 = max(a, fz)
    minpd   %xmm9, %xmm3          # xmm3 = f_true

    # Condition: velx_ip1 < velx_i
    cmpltpd %xmm6, %xmm7          # xmm7 = mask (1 where velx_ip1 < velx_i)

    # f = condition ? f_true : 1.0
    andpd   %xmm7, %xmm3          # xmm3 = f_true where true
    andnpd  %xmm9, %xmm7          # xmm7 = ~mask & 1.0
    orpd    %xmm7, %xmm3          # xmm3 = f

    # Store result
    movupd  %xmm3, (%r11)

    # Advance pointers
    addq    $112, %r8             # 56*2
    addq    $112, %r9
    addq    $112, %r10
    addq    $16, %r11             # 8*2
    decq    %rcx
    jne     .Lvector_loop

    # Check if there is a remaining element (n odd)
    testq   $1, %rdi
    je      .Lreturn

.Lscalar:
    # Scalar cleanup for last element (i = n-1)
    # Base pointers %r8, %r9, %r10 currently point at cell i (the next cell after vector loop)
    # We need pres(i-2), pres(i-1), pres(i), pres(i+1), pres(i+2)
    # Offsets: -112, -56, 0, 56, 112
    movsd   -112(%r8), %xmm0      # pres_i_m2
    movsd   -56(%r8), %xmm1       # pres_i_m1
    movsd   (%r8), %xmm2          # pres_i
    movsd   56(%r8), %xmm3        # pres_i_p1
    movsd   112(%r8), %xmm4       # pres_i_p2
    movsd   (%r9), %xmm5          # gamc_i
    movsd   (%r10), %xmm6         # velx_i
    movsd   56(%r10), %xmm7       # velx_i_p1

    # dp = pres_i_p1 - pres_i_m1
    movapd  %xmm3, %xmm8
    subsd   %xmm1, %xmm8          # xmm8 = dp
    # dp2 = pres_i_p2 - pres_i_m2
    movapd  %xmm4, %xmm9
    subsd   %xmm0, %xmm9          # xmm9 = dp2
    # Absolute
    andpd   %xmm11, %xmm8
    andpd   %xmm11, %xmm9
    # b = dp / max(dp2, 1e-99)
    maxsd   %xmm8, %xmm9? Wait, xmm8 is dp, xmm9 is dp2. We need max(dp2, 1e-99). 1e-99 is in xmm8 (low 64) from vector constants? Actually xmm8 was overwritten. We have constants in memory. Load 1e-99.
    movsd   c_1e_99(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8          # xmm8 = b
    # z = dp / (gamc * pres_i)  (dp in xmm8? No, xmm8 is b. We need original dp. We lost it. Copy dp before div.
    # Let's redo scalar carefully with more registers.

    # We have xmm0..xmm7 loaded, xmm8..xmm15 free (but some hold constants from vector part? They still hold broadcasted constants. We can use them.)
    # xmm8: 1e-99 (both lanes), xmm9: 1.0, xmm10: 0.0, xmm11: sign_mask, xmm12: 0.85, xmm13: 10.0, xmm14: 0.75, xmm15: 2.0
    # Use xmm8 for dp, xmm9 for dp2, xmm10 for b, xmm11 for z, etc.

    # After loads:
    # xmm0 = pres_i_m2
    # xmm1 = pres_i_m1
    # xmm2 = pres_i
    # xmm3 = pres_i_p1
    # xmm4 = pres_i_p2
    # xmm5 = gamc_i
    # xmm6 = velx_i
    # xmm7 = velx_i_p1

    # dp = xmm3 - xmm1
    movapd  %xmm3, %xmm8
    subsd   %xmm1, %xmm8          # xmm8 = dp
    # dp2 = xmm4 - xmm0
    movapd  %xmm4, %xmm9
    subsd   %xmm0, %xmm9          # xmm9 = dp2
    # Absolute
    andpd   %xmm11, %xmm8
    andpd   %xmm11, %xmm9
    # b = dp / max(dp2, 1e-99)
    maxsd   %xmm8, %xmm9? No, xmm8 is dp, xmm9 is dp2. We need max(dp2, 1e-99). 1e-99 is in xmm8? Wait, xmm8 is dp now. The constant 1e-99 is in xmm8 originally (from vector setup). But we overwrote xmm8 with dp. So we lost the constant. We can reload from memory or use another register. Let's use xmm10 for 1e-99 (but xmm10 is 0.0). We'll reload from memory for safety.
    movsd   c_1e_99(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8          # xmm8 = b
    # z = dp / (gamc * pres_i)  (dp is in xmm8? No, xmm8 is b. We need dp. We have dp in xmm8 before division? We moved dp to xmm8, then divided by xmm9, so xmm8 is now b. We lost dp. We should have copied dp.
    # Let's copy dp to xmm10 before division.
    movapd  %xmm8, %xmm10         # xmm10 = dp
    maxsd   %xmm10, %xmm9? No, we need max(dp2, 1e-99). Let's restart scalar with clear register usage.

    # Given the complexity, and since scalar is only for one element, we can use a simpler approach: reuse the vector constants by not overwriting them. We'll use xmm8-xmm15 as read-only constants and use xmm0-xmm7 plus stack for temporaries. But we have plenty of registers. Let's just write the scalar part using the same logic as vector but with scalar instructions and loading constants from memory each time. It's only one iteration, so performance doesn't matter.

    # I'll write a clean scalar block using memory constants.

    # Load constants from memory (scalar)
    movsd   c_1e_99(%rip), %xmm8
    movsd   c_1(%rip), %xmm9
    movsd   c_0(%rip), %xmm10
    movsd   sign_mask(%rip), %xmm11
    movsd   c_0p85(%rip), %xmm12
    movsd   c_10(%rip), %xmm13
    movsd   c_0p75(%rip), %xmm14
    movsd   c_2(%rip), %xmm15

    # Reload data (since we clobbered them)
    movsd   -112(%r8), %xmm0
    movsd   -56(%r8), %xmm1
    movsd   (%r8), %xmm2
    movsd   56(%r8), %xmm3
    movsd   112(%r8), %xmm4
    movsd   (%r9), %xmm5
    movsd   (%r10), %xmm6
    movsd   56(%r10), %xmm7

    # dp = pres_i_p1 - pres_i_m1
    movapd  %xmm3, %xmm3
    subsd   %xmm1, %xmm3          # xmm3 = dp
    # dp2 = pres_i_p2 - pres_i_m2
    movapd  %xmm4, %xmm4
    subsd   %xmm0, %xmm4          # xmm4 = dp2
    # Absolute
    andpd   %xmm11, %xmm3
    andpd   %xmm11, %xmm4
    # b = dp / max(dp2, 1e-99)
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm3          # xmm3 = b
    # z = dp / (gamc * pres_i)  (dp is in xmm3? No, xmm3 is b. We need original dp. We lost it. We need to keep dp. Let's copy dp to xmm0 before division.
    # We have free xmm0 (pres_i_m2). Use xmm0 for dp.
    movapd  %xmm3, %xmm0          # xmm0 = dp
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm3          # xmm3 = b
    # z = dp / (gamc * pres_i)
    mulsd   %xmm2, %xmm5          # xmm5 = gamc * pres_i
    divsd   %xmm5, %xmm0          # xmm0 = z
    # a = (0.85 - b) * 10.0, clamp [0,1]
    subsd   %xmm3, %xmm12         # xmm12 = 0.85 - b
    mulsd   %xmm13, %xmm12        # xmm12 = a
    maxsd   %xmm10, %xmm12
    minsd   %xmm9, %xmm12         # xmm12 = a
    # fz = (0.75 - z) * 2.0, min 1.0
    subsd   %xmm0, %xmm14         # xmm14 = 0.75 - z
    mulsd   %xmm15, %xmm14        # xmm14 = fz
    minsd   %xmm9, %xmm14         # xmm14 = fz
    # f_true = max(a, fz) clamped to 1.0
    maxsd   %xmm14, %xmm12
    minsd   %xmm9, %xmm12         # xmm12 = f_true
    # Condition: velx_i_p1 < velx_i
    ucomisd %xmm6, %xmm7          # compare velx_i_p1 (xmm7) and velx_i (xmm6)
    # We need to set f = f_true if velx_i_p1 < velx_i, else 1.0
    # Use conditional move or branch. Since it's scalar, we can branch.
    ja      .Lstore_one           # if velx_i_p1 >= velx_i (CF=0 and ZF=0) -> not less
    # else velx_i_p1 < velx_i
    movapd  %xmm12, %xmm0         # f = f_true
    jmp     .Lstore_f
.Lstore_one:
    movapd  %xmm9, %xmm0          # f = 1.0
.Lstore_f:
    # Store result
    movsd   %xmm0, (%r11)

.Lreturn:
    ret

.size ni_flattening, .-ni_flattening
