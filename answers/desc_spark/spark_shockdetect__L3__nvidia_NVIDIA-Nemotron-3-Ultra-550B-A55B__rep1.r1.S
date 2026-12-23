.section .rodata
.align 16
const_minus_0_2:
    .double -0.2
const_abs_mask:
    .quad 0x7fffffffffffffff

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = tiny (double)
    # rdx = shock (long*)

    # Load constants
    movsd   const_minus_0_2(%rip), %xmm1       # -0.2
    movq    const_abs_mask(%rip), %xmm2        # mask for absolute value (lower 64 bits = 0x7fffffffffffffff, upper 64 bits = 0)

    # Initialize pointer to cell 0 data (q + 7*1*8 = q + 56)
    leaq    56(%rsi), %r8                      # %r8 = pointer to cell i (starts at i=0)
    movq    %rdi, %rcx                         # %rcx = loop counter (n)
    testq   %rcx, %rcx
    jle     .Lend                              # n >= 1 per spec, but guard anyway

.Loop:
    # Offsets from %r8 (cell i):
    # cell i-1: -56, cell i: 0, cell i+1: +56
    # Within a cell (7 doubles): density(0), x-vel(8), y-vel(16), z-vel(24), pressure(32), gamma(40), int_energy(48)

    # Load densities (rho)
    movsd   -56(%r8), %xmm3                    # rho_{i-1}
    movsd   (%r8), %xmm4                       # rho_i
    movsd   56(%r8), %xmm5                     # rho_{i+1}

    # Load x-velocities (u)
    movsd   -48(%r8), %xmm6                    # u_{i-1}
    movsd   8(%r8), %xmm7                      # u_i
    movsd   64(%r8), %xmm8                     # u_{i+1}

    # Load pressures (p)
    movsd   -24(%r8), %xmm9                    # p_{i-1}
    movsd   32(%r8), %xmm10                    # p_i
    movsd   88(%r8), %xmm11                    # p_{i+1}

    # Load gammas (γ)
    movsd   -16(%r8), %xmm12                   # γ_{i-1}
    movsd   40(%r8), %xmm13                    # γ_i
    movsd   96(%r8), %xmm14                    # γ_{i+1}

    # Compute sound speeds: c = sqrt(γ * p / max(ρ, tiny))
    # Cell i-1
    maxsd   %xmm0, %xmm3                       # max(ρ_{i-1}, tiny)
    mulsd   %xmm9, %xmm12                      # γ_{i-1} * p_{i-1}
    divsd   %xmm3, %xmm12                      # (γ*p)/max_ρ
    sqrtsd  %xmm12, %xmm12                     # c_{i-1}

    # Cell i
    maxsd   %xmm0, %xmm4                       # max(ρ_i, tiny)
    mulsd   %xmm10, %xmm13                     # γ_i * p_i
    divsd   %xmm4, %xmm13                      # (γ*p)/max_ρ
    sqrtsd  %xmm13, %xmm13                     # c_i

    # Cell i+1
    maxsd   %xmm0, %xmm5                       # max(ρ_{i+1}, tiny)
    mulsd   %xmm11, %xmm14                     # γ_{i+1} * p_{i+1}
    divsd   %xmm5, %xmm14                      # (γ*p)/max_ρ
    sqrtsd  %xmm14, %xmm14                     # c_{i+1}

    # Condition 1: |p_{i+1} - p_{i-1}| >= min(p_{i-1}, p_i, p_{i+1})
    movsd   %xmm9, %xmm3                       # p_{i-1}
    minsd   %xmm10, %xmm3                      # min(p_{i-1}, p_i)
    minsd   %xmm11, %xmm3                      # p_min

    movsd   %xmm11, %xmm4                      # p_{i+1}
    subsd   %xmm9, %xmm4                       # dp = p_{i+1} - p_{i-1}
    andpd   %xmm2, %xmm4                       # abs_dp = |dp|

    ucomisd %xmm3, %xmm4                       # compare p_min and abs_dp
    setae   %al                                # al = 1 if abs_dp >= p_min

    # Condition 2: u_{i+1} - u_{i-1} <= -0.2 * min(c_{i-1}, c_i, c_{i+1})
    movsd   %xmm12, %xmm5                      # c_{i-1}
    minsd   %xmm13, %xmm5                      # min(c_{i-1}, c_i)
    minsd   %xmm14, %xmm5                      # c_min

    movsd   %xmm8, %xmm9                       # u_{i+1}
    subsd   %xmm6, %xmm9                       # du = u_{i+1} - u_{i-1}

    movsd   %xmm1, %xmm10                      # -0.2
    mulsd   %xmm5, %xmm10                      # threshold = -0.2 * c_min

    ucomisd %xmm10, %xmm9                      # compare threshold and du
    setbe   %r10b                              # r10b = 1 if du <= threshold

    # Combine conditions
    andb    %r10b, %al
    movzbq  %al, %rax                          # rax = 0 or 1

    # Store result
    movq    %rax, (%rdx)

    # Advance pointers
    addq    $56, %r8                           # next cell i
    addq    $8, %rdx                           # next shock element

    decq    %rcx
    jnz     .Loop

.Lend:
    ret
.size spark_shockdetect, .-spark_shockdetect
