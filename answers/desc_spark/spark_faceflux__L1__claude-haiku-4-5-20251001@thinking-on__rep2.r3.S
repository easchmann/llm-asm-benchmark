.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movl %ecx, %r15d           # hybrid
    movq 16(%rbp), %rbx        # flux
    
    # Allocate space on stack for parameters and arrays
    # Parameters: tiny, smalldens, smallpres, cvisc (4*8 = 32 bytes)
    # Arrays: flat (n+2)*8, left (n+2)*56, right (n+2)*56
    movq %r12, %rax
    addq $2, %rax
    movq %rax, %rcx
    imulq $120, %rcx           # (n+2)*120 total for arrays
    addq $32, %rcx             # + 32 for parameters
    subq %rcx, %rsp
    andq $-32, %rsp
    
    # Save parameters at fixed offsets
    movsd %xmm0, -32(%rbp)     # tiny
    movsd %xmm1, -24(%rbp)     # smalldens
    movsd %xmm2, -16(%rbp)     # smallpres
    movsd %xmm3, -8(%rbp)      # cvisc
    
    # Set up array pointers
    movq %r12, %rax
    addq $2, %rax
    movq %rsp, %r8             # r8 = flat array base
    leaq (%rsp,%rax,8), %r9    # r9 = left array base
    imulq $56, %rax
    addq %rsp, %rax
    movq %r12, %rcx
    addq $2, %rcx
    imulq $56, %rcx
    leaq (%rsp,%rcx), %r10     # r10 = right array base
    
    # Step 1: Compute flattening coefficients for c = -1..n
    movq $-1, %rsi             # c = -1
    
.L_flat_loop:
    cmpq %r12, %rsi
    jg .L_flat_done
    
    movsd .LC_1p0(%rip), %xmm4 # m = 1.0
    movq %rsi, %rcx
    subq $1, %rcx              # j = c-1
    
.L_flat_j:
    cmpq %rsi, %rcx
    jg .L_flat_j_done
    
    # Get indices for p[j+1], p[j-1], p[j+2], p[j-2]
    # Formula: p[i] is at offset 7*8*(i+4) + 4*8 = 56*(i+4) + 32
    
    movq %rcx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm5 # p[j+1]
    
    movq %rcx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm6 # p[j-1]
    
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd .LC_abs_mask(%rip), %xmm7 # |p[j+1] - p[j-1]| = d1
    
    movq %rcx, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm8 # p[j+2]
    
    movq %rcx, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm9 # p[j-2]
    
    movsd %xmm8, %xmm10
    subsd %xmm9, %xmm10
    andpd .LC_abs_mask(%rip), %xmm10 # |p[j+2] - p[j-2]| = d2
    
    movsd .LC_1e99(%rip), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm7, %xmm6
    divsd %xmm11, %xmm6        # beta = d1 / max(d2, 1e-99)
    
    # Get gamma[j] and p[j]
    movq %rcx, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 40(%r13,%rax), %xmm8 # gamma[j]
    movsd 32(%r13,%rax), %xmm9 # p[j]
    
    movsd %xmm8, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11       # z = d1 / (gamma[j] * p[j])
    
    # Compute g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .LC_0p85(%rip), %xmm9
    subsd %xmm6, %xmm9
    movsd .LC_0p1(%rip), %xmm10
    divsd %xmm10, %xmm9
    xorpd %xmm10, %xmm10
    maxsd %xmm10, %xmm9
    movsd .LC_1p0(%rip), %xmm10
    minsd %xmm10, %xmm9        # g
    
    # Check if u[j+1] < u[j-1]
    movq %rcx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm5  # u[j+1]
    
    movq %rcx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm6  # u[j-1]
    
    comisd %xmm6, %xmm5
    jae .L_flat_u_not_less
    
    # If u[j+1] < u[j-1], also check z criterion
    movsd .LC_0p75(%rip), %xmm5
    subsd .LC_0p25(%rip), %xmm5 # 0.5
    movsd .LC_0p75(%rip), %xmm6
    subsd %xmm11, %xmm6        # 0.75 - z
    divsd %xmm5, %xmm6
    maxsd %xmm6, %xmm9
    
.L_flat_u_not_less:
    minsd %xmm9, %xmm4
    
    incq %rcx
    cmpq %rsi, %rcx
    jle .L_flat_j
    
.L_flat_j_done:
    # Store flat[c+1]
    movq %rsi, %rax
    addq $1, %rax
    addq $1, %rax
    imulq $8, %rax
    movsd %xmm4, (%r8,%rax)
    
    incq %rsi
    jmp .L_flat_loop
    
.L_flat_done:
    # Step 2: Face state reconstruction using WENO
    movq $-1, %rsi             # c = -1
    
.L_recon_loop:
    cmpq %r12, %rsi
    jg .L_recon_done
    
    xorq %rcx, %rcx            # k = 0
    
.L_recon_k:
    cmpq $7, %rcx
    jge .L_recon_k_done
    
    # Load s0..s4 for variable k at cells c-2..c+2
    movq %rsi, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm0   # s0
    
    movq %rsi, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm1   # s1
    
    movq %rsi, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm2   # s2
    
    movq %rsi, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm3   # s3
    
    movq %rsi, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm4   # s4
    
    # Compute smoothness indicators
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5         # s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd .LC_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm7
    movsd .LC_4p0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm2, %xmm7
    movsd .LC_3p0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd .LC_0p25(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6        # b1
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd .LC_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    movsd .LC_0p25(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7        # b2
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    movsd .LC_13_12(%rip), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd %xmm2, %xmm5
    movsd .LC_3p0(%rip), %xmm9
    mulsd %xmm9, %xmm5
    movsd %xmm3, %xmm9
    movsd .LC_4p0(%rip), %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm9, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm9
    mulsd %xmm5, %xmm9
    movsd .LC_0p25(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8        # b3
    
    # tau = |b1 - b3|
    movsd %xmm6, %xmm5
    subsd %xmm8, %xmm5
    andpd .LC_abs_mask(%rip), %xmm5
    
    # Compute weights for right stencil: d = (0.1, 0.6, 0.3)
    movsd .LC_1e36(%rip), %xmm9
    
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm5, %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1p0(%rip), %xmm11 # c1
    
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm5, %xmm12
    divsd %xmm10, %xmm12
    addsd .LC_1p0(%rip), %xmm12 # c2
    
    movsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm5, %xmm13
    divsd %xmm10, %xmm13
    addsd .LC_1p0(%rip), %xmm13 # c3
    
    # a_k = d_k * c_k for right
    movsd .LC_0p1(%rip), %xmm9
    mulsd %xmm11, %xmm9
    movsd .LC_0p6(%rip), %xmm10
    mulsd %xmm12, %xmm10
    movsd .LC_0p3(%rip), %xmm14
    mulsd %xmm13, %xmm14
    
    movsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    addsd %xmm14, %xmm11
    
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12       # w1
    movsd %xmm10, %xmm13
    divsd %xmm11, %xmm13       # w2
    movsd %xmm14, %xmm15
    divsd %xmm11, %xmm15       # w3
    
    # Right stencil value
    movsd .LC_2p0(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .LC_7p0(%rip), %xmm10
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm5
    movsd .LC_11p0(%rip), %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm5
    movsd .LC_6p0(%rip), %xmm10
    divsd %xmm10, %xmm5
    mulsd %xmm12, %xmm5
    
    movsd .LC_m1p0(%rip), %xmm10
    mulsd %xmm1, %xmm10
    movsd .LC_5p0(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_2p0(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_6p0(%rip), %xmm14
    divsd %xmm14, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm5
    
    movsd .LC_2p0(%rip), %xmm10
    mulsd %xmm2, %xmm10
    movsd .LC_5p0(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_m1p0(%rip), %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_6p0(%rip), %xmm14
    divsd %xmm14, %xmm10
    mulsd %xmm15, %xmm10
    addsd %xmm10, %xmm5       # r (right value)
    
    # For left stencil: d = (0.3, 0.6, 0.1), c_k same as above
    movsd .LC_0p3(%rip), %xmm9
    mulsd %xmm11, %xmm9
    movsd .LC_0p6(%rip), %xmm10
    mulsd %xmm12, %xmm10
    movsd .LC_0p1(%rip), %xmm14
    mulsd %xmm13, %xmm14
    
    movsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    addsd %xmm14, %xmm11
    
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12       # w1
    movsd %xmm10, %xmm13
    divsd %xmm11, %xmm13       # w2
    movsd %xmm14, %xmm15
    divsd %xmm11, %xmm15       # w3
    
    # Left stencil value
    movsd .LC_m1p0(%rip), %xmm6
    mulsd %xmm0, %xmm6
    movsd .LC_5p0(%rip), %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm10, %xmm6
    movsd .LC_2p0(%rip), %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm6
    movsd .LC_6p0(%rip), %xmm10
    divsd %xmm10, %xmm6
    mulsd %xmm12, %xmm6
    
    movsd .LC_2p0(%rip), %xmm10
    mulsd %xmm1, %xmm10
    movsd .LC_5p0(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_m1p0(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_6p0(%rip), %xmm14
    divsd %xmm14, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm6
    
    movsd .LC_11p0(%rip), %xmm10
    mulsd %xmm2, %xmm10
    movsd .LC_7p0(%rip), %xmm14
    mulsd %xmm3, %xmm14
    subsd %xmm14, %xmm10
    movsd .LC_2p0(%rip), %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm10
    movsd .LC_6p0(%rip), %xmm14
    divsd %xmm14, %xmm10
    mulsd %xmm15, %xmm10
    addsd %xmm10, %xmm6       # l (left value)
    
    # Apply flattening: r = flat[c+1]*r + (1-flat[c+1])*s2
    movq %rsi, %rax
    addq $1, %rax
    addq $1, %rax
    imulq $8, %rax
    movsd (%r8,%rax), %xmm7    # flat[c+1]
    
    movsd .LC_1p0(%rip), %xmm8
    movsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    
    movsd %xmm7, %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9       # r_flat
    
    movsd %xmm7, %xmm10
    mulsd %xmm6, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10      # l_flat
    
    # Monotonicity limiter
    movsd %xmm9, %xmm11
    subsd %xmm2, %xmm11
    movsd %xmm2, %xmm12
    subsd %xmm10, %xmm12
    mulsd %xmm12, %xmm11
    
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm11
    ja .L_no_limit
    movsd %xmm2, %xmm9
    movsd %xmm2, %xmm10
    
.L_no_limit:
    # Store in right and left arrays
    movq %rsi, %rax
    addq $1, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rdx, %rax
    movsd %xmm9, (%r10,%rax)
    movsd %xmm10, (%r9,%rax)
    
    incq %rcx
    jmp .L_recon_k
    
.L_recon_k_done:
    # Apply density and pressure floors
    movq %rsi, %rax
    addq $1, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd (%r10,%rax), %xmm5
    movsd -24(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r10,%rax)
    
    movsd 32(%r10,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%r10,%rax)
    
    movsd (%r9,%rax), %xmm5
    movsd -24(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r9,%rax)
    
    movsd 32(%r9,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%r9,%rax)
    
    incq %rsi
    jmp .L_recon_loop
    
.L_recon_done:
    # Step 3 & 4: Riemann solver and artificial viscosity
    xorq %rsi, %rsi            # f = 0
    
.L_flux_loop:
    cmpq %r12, %rsi
    jg .L_flux_done
    
    # L = right[f]
    movq %rsi, %rax
    addq $1, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd (%r10,%rax), %xmm4   # rho_L
    movsd 8(%r10,%rax), %xmm5  # u_L
    movsd 16(%r10,%rax), %xmm6 # v_L
    movsd 24(%r10,%rax), %xmm7 # w_L
    movsd 32(%r10,%rax), %xmm8 # p_L
    movsd 48(%r10,%rax), %xmm14 # re_L
    
    # R = left[f+1]
    movq %rsi, %rax
    addq $2, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd (%r9,%rax), %xmm9    # rho_R
    movsd 8(%r9,%rax), %xmm10  # u_R
    movsd 16(%r9,%rax), %xmm11 # v_R
    movsd 24(%r9,%rax), %xmm12 # w_R
    movsd 32(%r9,%rax), %xmm13 # p_R
    movsd 48(%r9,%rax), %xmm15 # re_R
    
    # Check for tiny
    movsd -32(%rbp), %xmm0
    xorpd %xmm2, %xmm2
    
    comisd %xmm2, %xmm4
    jbe .L_zero_flux
    comisd %xmm0, %xmm4
    jb .L_zero_flux
    comisd %xmm2, %xmm9
    jbe .L_zero_flux
    comisd %xmm0, %xmm9
    jb .L_zero_flux
    comisd %xmm2, %xmm8
    jbe .L_zero_flux
    comisd %xmm0, %xmm8
    jb .L_zero_flux
    comisd %xmm2, %xmm13
    jbe .L_zero_flux
    comisd %xmm0, %xmm13
    jb .L_zero_flux
    
    # Compute flux using left state
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm8, %xmm3
    
    movsd %xmm4, %xmm11
    mulsd %xmm5, %xmm11
    mulsd %xmm6, %xmm11
    
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    
    # E_L
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm14, %xmm0
    
    movsd %xmm0, %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    
    jmp .L_store_flux
    
.L_zero_flux:
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm11, %xmm11
    xorpd %xmm12, %xmm12
    xorpd %xmm1, %xmm1
    
.L_store_flux:
    # Add artificial viscosity (simplified: nu term)
    movsd %xmm10, %xmm0
    subsd %xmm5, %xmm0
    movsd .LC_m1p0(%rip), %xmm14
    mulsd %xmm14, %xmm0
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm0
    movsd -8(%rbp), %xmm14
    mulsd %xmm14, %xmm0       # nu
    
    # Get density/energy of cells f-1 and f
    movq %rsi, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm14 # rho_A
    movsd 48(%r13,%rax), %xmm14 # re_A (overwrite)
    
    movq %rsi, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm14 # rho_B
    
    # Add nu term to flux
    movsd %xmm14, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm2
    
    # Store flux[5*f + v]
    movq %rsi, %rax
    imulq $40, %rax
    
    movsd %xmm2, (%rbx,%rax)
    movsd %xmm3, 8(%rbx,%rax)
    movsd %xmm11, 16(%rbx,%rax)
    movsd %xmm12, 24(%rbx,%rax)
    movsd %xmm1, 32(%rbx,%rax)
    
    incq %rsi
    jmp .L_flux_loop
    
.L_flux_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    retq

.section .rodata
.align 8
.LC_0p1:    .double 0.1
.LC_0p25:   .double 0.25
.LC_0p3:    .double 0.3
.LC_0p5:    .double 0.5
.LC_0p6:    .double 0.6
.LC_0p75:   .double 0.75
.LC_0p85:   .double 0.85
.LC_1p0:    .double 1.0
.LC_2p0:    .double 2.0
.LC_3p0:    .double 3.0
.LC_4p0:    .double 4.0
.LC_5p0:    .double 5.0
.LC_6p0:    .double 6.0
.LC_7p0:    .double 7.0
.LC_11p0:   .double 11.0
.LC_m1p0:   .double -1.0
.LC_13_12:  .double 1.083333333333333
.LC_1e36:   .double 1e-36
.LC_1e99:   .double 1e-99
.LC_abs_mask: .quad 0x7fffffffffffffff
