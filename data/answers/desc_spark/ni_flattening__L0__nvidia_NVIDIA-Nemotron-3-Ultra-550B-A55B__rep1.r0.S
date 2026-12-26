.section .rodata
.align 16
LC_1e_99:   .double 1e-99
LC_0_85:    .double 0.85
LC_0_10:    .double 0.10
LC_0_75:    .double 0.75
LC_0_50:    .double 0.50
LC_1_0:     .double 1.0
LC_0_0:     .double 0.0
LC_abs_mask:.quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Load constants into xmm8-xmm15
    movsd   LC_1e_99(%rip), %xmm8
    movsd   LC_0_85(%rip), %xmm9
    movsd   LC_0_10(%rip), %xmm10
    movsd   LC_0_75(%rip), %xmm11
    movsd   LC_0_50(%rip), %xmm12
    movsd   LC_1_0(%rip), %xmm13
    movsd   LC_0_0(%rip), %xmm14
    movq    LC_abs_mask(%rip), %xmm15

    # base pointer for cell i: q + 14*8 = q + 112
    lea     112(%rsi), %r9
    xor     %rcx, %rcx              # i = 0

.Lloop:
    # ----- dp = |PRES(i+1) - PRES(i-1)| -----
    movsd   88(%r9), %xmm0          # PRES(i+1)
    subsd   -24(%r9), %xmm0         # PRES(i+1) - PRES(i-1)
    andpd   %xmm15, %xmm0           # |dp|
    movapd  %xmm0, %xmm3            # save |dp| in xmm3

    # ----- dp2 = |PRES(i+2) - PRES(i-2)| -----
    movsd   144(%r9), %xmm1         # PRES(i+2)
    subsd   -80(%r9), %xmm1         # PRES(i+2) - PRES(i-2)
    andpd   %xmm15, %xmm1           # |dp2|

    # ----- denom = max(dp2, 1e-99) -----
    movapd  %xmm8, %xmm2            # 1e-99
    maxsd   %xmm1, %xmm2            # denom

    # ----- b = dp / denom -----
    divsd   %xmm2, %xmm0            # b = |dp| / denom

    # ----- z = dp / (GAMC(i) * PRES(i)) -----
    movsd   40(%r9), %xmm1          # GAMC(i)
    movsd   32(%r9), %xmm2          # PRES(i)
    mulsd   %xmm2, %xmm1            # GAMC * PRES
    divsd   %xmm1, %xmm3            # z = |dp| / (GAMC*PRES)

    # ----- a = (0.85 - b) / 0.10 -----
    movapd  %xmm9, %xmm4            # 0.85
    subsd   %xmm0, %xmm4            # 0.85 - b
    divsd   %xmm10, %xmm4           # a = (0.85 - b) / 0.10

    # ----- clamp a to [0, 1] -----
    maxsd   %xmm14, %xmm4           # max(a, 0)
    minsd   %xmm13, %xmm4           # min(a, 1)

    # ----- f = 1.0 -----
    movapd  %xmm13, %xmm5           # f = 1.0

    # ----- load velocities -----
    movsd   8(%r9), %xmm6           # VELX(i)
    movsd   64(%r9), %xmm7          # VELX(i+1)

    # ----- if (VELX(i+1) < VELX(i)) compute fz and update f -----
    ucomisd %xmm6, %xmm7            # compare VELX(i+1) with VELX(i)
    jae     .Lskip_fz               # jump if VELX(i+1) >= VELX(i)

    # compute fz = min((0.75 - z)/0.50, 1.0)
    movapd  %xmm11, %xmm0           # 0.75
    subsd   %xmm3, %xmm0            # 0.75 - z
    divsd   %xmm12, %xmm0           # /0.50
    minsd   %xmm13, %xmm0           # min(fz, 1.0)

    # f = max(a, fz)
    maxsd   %xmm4, %xmm0            # max(a, fz)
    movapd  %xmm0, %xmm5            # f = max(a, fz)

.Lskip_fz:
    # ----- flat[i] = min(f, 1.0) -----
    minsd   %xmm13, %xmm5
    movsd   %xmm5, (%rdx, %rcx, 8)  # store result

    # ----- next iteration -----
    inc     %rcx
    add     $56, %r9                # advance to next cell (7 doubles * 8 bytes)
    cmp     %rdi, %rcx
    jl      .Lloop

    ret
.size ni_flattening, .-ni_flattening
