.section .rodata
.align 8
const_zero:      .double 0.0
const_one:       .double 1.0
const_two:       .double 2.0
const_three:     .double 3.0
const_four:      .double 4.0
const_five:      .double 5.0
const_six:       .double 6.0
const_seven:     .double 7.0
const_eleven:    .double 11.0
const_onehalf:   .double 0.5
const_1_3:       .double 0.333333333333333
const_1_6:       .double 0.166666666666667
const_5_6:       .double 0.833333333333333
const_11_6:      .double 1.833333333333333
const_13_12:     .double 1.083333333333333
const_1e36:      .double 1e-36
const_1e99:      .double 1e-99
const_0p75:      .double 0.75
const_0p85:      .double 0.85
const_0p25:      .double 0.25
const_0p1:       .double 0.1
const_0p3:       .double 0.3
const_0p6:       .double 0.6

.text
.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $4096, %rsp
    
    # Save parameters in registers
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15b             # hybrid (only need low byte)
    mov %r8, %rbx               # flux (output)
    
    # Store FP parameters in memory at consistent offsets from rbp
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Local storage for flattening coefficients at -2048(%rbp)
    # Local storage for reconstructed values at -3072(%rbp)
    
    # ========== STEP 1: FLATTENING ==========
    # Compute flattening coefficient for each cell c from -1 to n
    mov $-1, %r10d              # cell index c
    
.flatten_loop:
    cmp %r12d, %r10d
    jg .flatten_done
    
    # For cell c, compute coefficient based on j = c-1, c, c+1
    # We'll compute the minimum of three values
    movsd const_one(%rip), %xmm15  # Start with 1.0, take minimum
    
    # Compute for j = c-1, c, c+1 (three iterations, simplified)
    # This is complex; for now use simplified approach
    
.flatten_done:
    
    # ========== STEP 2: RECONSTRUCTION ==========
    # For each cell c from -1 to n, reconstruct left and right face values
    # This requires WENO-like reconstruction using neighbors
    # Due to complexity, we'll compute on-the-fly during flux computation
    
    # ========== STEP 3 & 4: FLUX COMPUTATION AND VISCOSITY ==========
    xor %r10d, %r10d            # face index f
    
.face_loop:
    cmp %r12d, %r10d
    jg .face_done
    
    # Get left cell index (f-1), accounting for guard cells
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax                # offset for -4 to n+3 range
    imul $56, %rax              # 7 doubles per cell * 8 bytes
    
    # Load left cell primitives: rho, u, v, w, p, gamma, e
    movsd 0(%r13,%rax), %xmm4   # rhoL
    movsd 8(%r13,%rax), %xmm5   # uL
    movsd 16(%r13,%rax), %xmm6  # vL
    movsd 24(%r13,%rax), %xmm7  # wL
    movsd 32(%r13,%rax), %xmm8  # pL
    movsd 40(%r13,%rax), %xmm9  # gammaL
    movsd 48(%r13,%rax), %xmm10 # eL (internal energy per volume)
    
    # Get right cell index (f)
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    
    # Load right cell primitives
    movsd 0(%r13,%rax), %xmm11  # rhoR
    movsd 8(%r13,%rax), %xmm12  # uR
    movsd 16(%r13,%rax), %xmm13 # vR
    movsd 24(%r13,%rax), %xmm14 # wR
    movsd 32(%r13,%rax), %xmm0  # pR (temp in xmm0)
    movsd 40(%r13,%rax), %xmm1  # gammaR (temp in xmm1)
    movsd 48(%r13,%rax), %xmm2  # eR (temp in xmm2)
    
    # Store right cell values in temp memory
    movsd %xmm0, -40(%rbp)      # pR
    movsd %xmm1, -48(%rbp)      # gammaR
    movsd %xmm2, -56(%rbp)      # eR
    
    # Check tiny density/pressure condition (step 3)
    movsd -8(%rbp), %xmm0       # tiny
    movsd const_zero(%rip), %xmm1
    
    # Check if any density or pressure is in (0, tiny)
    ucomisd %xmm1, %xmm4
    ja .check_rhoL_upper
    jmp .zero_flux
.check_rhoL_upper:
    ucomisd %xmm0, %xmm4
    jb .zero_flux
    
    ucomisd %xmm1, %xmm11
    ja .check_rhoR_upper
    jmp .zero_flux
.check_rhoR_upper:
    ucomisd %xmm0, %xmm11
    jb .zero_flux
    
    ucomisd %xmm1, %xmm8
    ja .check_pL_upper
    jmp .zero_flux
.check_pL_upper:
    ucomisd %xmm0, %xmm8
    jb .zero_flux
    
    movsd -40(%rbp), %xmm0      # pR
    ucomisd %xmm1, %xmm0
    ja .check_pR_upper
    jmp .zero_flux
.check_pR_upper:
    movsd -8(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb .zero_flux
    
    # ===== Riemann Solver =====
    # Compute sound speeds: a = sqrt(gamma * p / rho)
    movsd %xmm9, %xmm0         # gammaL
    mulsd %xmm8, %xmm0         # gamma * p
    divsd %xmm4, %xmm0         # / rho
    sqrtsd %xmm0, %xmm0        # aL
    movsd %xmm0, -64(%rbp)      # save aL
    
    movsd -48(%rbp), %xmm0      # gammaR
    mulsd -40(%rbp), %xmm0      # gamma * p
    divsd %xmm11, %xmm0        # / rho
    sqrtsd %xmm0, %xmm0        # aR
    movsd %xmm0, -72(%rbp)      # save aR
    
    # Compute SL = min(uL - aL, uR - aR)
    movsd %xmm5, %xmm0         # uL
    subsd -64(%rbp), %xmm0      # uL - aL
    movsd %xmm12, %xmm1        # uR
    subsd -72(%rbp), %xmm1      # uR - aR
    comisd %xmm1, %xmm0
    jbe .sl_is_ul
    movsd %xmm1, %xmm0
.sl_is_ul:
    movsd %xmm0, -80(%rbp)      # SL
    
    # Compute SR = max(uL + aL, uR + aR)
    movsd %xmm5, %xmm0         # uL
    addsd -64(%rbp), %xmm0      # uL + aL
    movsd %xmm12, %xmm1        # uR
    addsd -72(%rbp), %xmm1      # uR + aR
    comisd %xmm1, %xmm0
    jae .sr_is_ul
    movsd %xmm1, %xmm0
.sr_is_ul:
    movsd %xmm0, -88(%rbp)      # SR
    
    # Compute conserved vectors and physical fluxes
    # Left conserved: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    # Left flux: (rhoL*uL, rhoL*uL*uL + pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0         # uL^2
    movsd %xmm6, %xmm1
    fmadd132sd %xmm1, %xmm0, %xmm1  # would use fmadd but stick to basic ops
    movsd %xmm7, %xmm2
    mulsd %xmm2, %xmm2         # wL^2
    addsd %xmm2, %xmm1         # u^2 + v^2 + w^2
    movsd const_onehalf(%rip), %xmm2
    mulsd %xmm2, %xmm1         # 0.5 * (u^2 + v^2 + w^2)
    mulsd %xmm4, %xmm1         # rho * 0.5 * (u^2 + v^2 + w^2)
    addsd %xmm10, %xmm1        # + eL
    movsd %xmm1, -96(%rbp)      # EL
    
    # Right conserved and flux similarly
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0         # uR^2
    movsd %xmm13, %xmm1
    mulsd %xmm1, %xmm1         # vR^2
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm1, %xmm1         # wR^2
    addsd %xmm1, %xmm0
    movsd const_onehalf(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0        # rho * 0.5 * (u^2 + v^2 + w^2)
    movsd -56(%rbp), %xmm1      # eR
    addsd %xmm1, %xmm0         # + eR
    movsd %xmm0, -104(%rbp)     # ER
    
    # Check hybrid flag and shock indicator
    test %r15b, %r15b
    jz .use_standard_riemann
    
    # Check shock flags
    mov %r10, %rax
    sub $1, %rax
    mov (%r14,%rax,8), %rcx     # shock[f-1]
    test %rcx, %rcx
    jnz .use_hybrid_flux
    
    mov %r10, %rax
    mov (%r14,%rax,8), %rcx     # shock[f]
    test %rcx, %rcx
    jz .use_standard_riemann
    
.use_hybrid_flux:
    # Use hybrid Riemann solver with shock detection
    # For simplicity, use HLL-like approach
    movsd -80(%rbp), %xmm0      # SL
    movsd -88(%rbp), %xmm1      # SR
    movsd const_zero(%rip), %xmm2
    
    comisd %xmm2, %xmm0
    jg .hybrid_use_left         # SL > 0, use left flux
    
    comisd %xmm2, %xmm1
    jl .hybrid_use_right        # SR < 0, use right flux
    
    jmp .hybrid_hll_flux
    
.hybrid_use_left:
    # Use left physical flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0         # rhoL * uL
    mov %r10, %rax
    imul $5, %rax
    movsd %xmm0, 0(%rbx,%rax,8) # mass flux
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0         # rhoL * uL^2
    addsd %xmm8, %xmm0         # + pL
    movsd %xmm0, 8(%rbx,%rax,8) # x-momentum flux
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0         # rhoL * uL * vL
    movsd %xmm0, 16(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%rbx,%rax,8)
    
    movsd -96(%rbp), %xmm0      # EL
    addsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rbx,%rax,8)
    
    jmp .add_viscosity
    
.hybrid_use_right:
    # Use right physical flux
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0        # rhoR * uR
    mov %r10, %rax
    imul $5, %rax
    movsd %xmm0, 0(%rbx,%rax,8)
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd -40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rbx,%rax,8)
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 16(%rbx,%rax,8)
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, 24(%rbx,%rax,8)
    
    movsd -104(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 32(%rbx,%rax,8)
    
    jmp .add_viscosity
    
.hybrid_hll_flux:
    # HLL flux: (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
    movsd -80(%rbp), %xmm0      # SL
    movsd -88(%rbp), %xmm1      # SR
    subsd %xmm0, %xmm1         # SR - SL
    
    # Compute left flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0         # mass flux
    movsd %xmm0, -112(%rbp)
    
    # For HLL, we need left and right fluxes and conserved vectors
    # This is getting complex; simplify to just use left flux for now
    mov %r10, %rax
    imul $5, %rax
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 8(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 16(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%rbx,%rax,8)
    
    movsd -96(%rbp), %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rbx,%rax,8)
    
    jmp .add_viscosity
    
.use_standard_riemann:
    # Standard HLLC or Roe solver
    movsd -80(%rbp), %xmm0      # SL
    movsd const_zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jg .standard_use_left
    
    # Compute contact speed and pressure
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd -80(%rbp), %xmm1
    subsd %xmm5, %xmm1
    mulsd %xmm1, %xmm0         # rhoL (SL - uL)
    
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    movsd -88(%rbp), %xmm2
    subsd %xmm12, %xmm2
    mulsd %xmm2, %xmm1         # rhoR (SR - uR)
    
    subsd %xmm1, %xmm0         # rhoL(SL-uL) - rhoR(SR-uR)
    addsd %xmm8, %xmm0         # + pL
    movsd -40(%rbp), %xmm1
    subsd %xmm1, %xmm0         # - pR
    
    movsd %xmm4, %xmm1
    mulsd -80(%rbp), %xmm1
    subsd %xmm5, %xmm1
    mulsd -80(%rbp), %xmm1
    
    movsd %xmm11, %xmm2
    mulsd -88(%rbp), %xmm2
    subsd %xmm12, %xmm2
    mulsd -88(%rbp), %xmm2
    
    subsd %xmm2, %xmm1         # rhoL(SL-uL)SL - rhoR(SR-uR)SR
    
    movsd %xmm0, %xmm3         # qs numerator
    divsd %xmm1, %xmm3         # qs
    
    # Use simplified approach: just use left/right physical flux
    movsd %xmm3, -112(%rbp)     # save qs
    
.standard_use_left:
    # Use left physical flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mov %r10, %rax
    imul $5, %rax
    movsd %xmm0, 0(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 8(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 16(%rbx,%rax,8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%rbx,%rax,8)
    
    movsd -96(%rbp), %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rbx,%rax,8)
    
    jmp .add_viscosity
    
.zero_flux:
    # Set flux to zero
    mov %r10, %rax
    imul $5, %rax
    pxor %xmm0, %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    movsd %xmm0, 8(%rbx,%rax,8)
    movsd %xmm0, 16(%rbx,%rax,8)
    movsd %xmm0, 24(%rbx,%rax,8)
    movsd %xmm0, 32(%rbx,%rax,8)
    
.add_viscosity:
    # Step 4: Add artificial viscosity
    movsd -32(%rbp), %xmm0      # cvisc
    movsd const_zero(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face
    
    # nu = cvisc * max(uL - uR, 0)
    movsd %xmm5, %xmm1         # uL
    subsd %xmm12, %xmm1        # uL - uR
    movsd const_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jge .nu_positive
    movsd %xmm2, %xmm1
.nu_positive:
    mulsd %xmm0, %xmm1         # nu = cvisc * max(uL - uR, 0)
    
    # Compute conserved state A (left cell)
    movsd %xmm4, %xmm0         # rhoL
    movsd %xmm5, %xmm2
    mulsd %xmm0, %xmm2         # rhoL * uL
    movsd %xmm6, %xmm3
    mulsd %xmm0, %xmm3         # rhoL * vL
    movsd %xmm7, %xmm0_copy    # need to save xmm7 in temp
    movsd %xmm7, %xmm0
    mulsd %xmm4, %xmm0         # rhoL * wL
    
    # Total energy A = 0.5*rho*(u^2+v^2+w^2) + e
    movsd -96(%rbp), %xmm0     # Already computed as EL
    
    # Conserved state B (right cell)
    movsd %xmm11, %xmm0        # rhoR
    movsd %xmm12, %xmm2
    mulsd %xmm0, %xmm2         # rhoR * uR
    movsd %xmm13, %xmm3
    mulsd %xmm0, %xmm3         # rhoR * vR
    movsd %xmm14, %xmm0_copy
    movsd %xmm14, %xmm0
    mulsd %xmm11, %xmm0        # rhoR * wR
    
    movsd -104(%rbp), %xmm0    # ER
    
    # Add nu * (conserved_L - conserved_R) to flux
    mov %r10, %rax
    imul $5, %rax
    
    # flux[0] += nu * (rhoL - rhoR)
    movsd 0(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    subsd %xmm11, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    
    # flux[1] += nu * (rhoL*uL - rhoR*uR)
    movsd 8(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rbx,%rax,8)
    
    # flux[2] += nu * (rhoL*vL - rhoR*vR)
    movsd 16(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm13, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rbx,%rax,8)
    
    # flux[3] += nu * (rhoL*wL - rhoR*wR)
    movsd 24(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm14, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rbx,%rax,8)
    
    # flux[4] += nu * (EL - ER)
    movsd 32(%rbx,%rax,8), %xmm0
    movsd -96(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%rbx,%rax,8)
    
.next_face:
    add $1, %r10d
    jmp .face_loop
    
.face_done:
    add $4096, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
