.section .rodata
.align 8
const_zero:     .double 0.0
const_one:      .double 1.0
const_onehalf:  .double 0.5
const_2:        .double 2.0
const_1e36:     .double 1e-36
const_1e99:     .double 1e-99
const_0p75:     .double 0.75
const_0p85:     .double 0.85
const_0p25:     .double 0.25
const_1p08333:  .double 1.083333333333333
const_0p25:     .double 0.25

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
    
    sub $2048, %rsp
    
    # Save parameters in registers/memory
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid (in r15)
    mov %r8, %rbx               # flux
    
    # Store FP parameters (use offsets below saved registers)
    movsd %xmm0, -48(%rbp)      # tiny
    movsd %xmm1, -56(%rbp)      # smalldens
    movsd %xmm2, -64(%rbp)      # smallpres
    movsd %xmm3, -72(%rbp)      # cvisc
    
    # Local storage base (plenty of room for temporary arrays)
    # Flattening coefficients at -200(%rbp) onwards
    
    # Main loop through faces
    xor %r10d, %r10d            # face index f
    
.face_loop:
    cmp %r12d, %r10d
    jge .face_done
    
    # Get left cell index (f-1) in range [-4, n+3]
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax                # index in extended array
    imul $7, %rax               # 7 doubles per cell
    
    # Load left cell primitives q[cell]
    movsd 0(%r13,%rax,8), %xmm4 # rhoL
    movsd 8(%r13,%rax,8), %xmm5 # uL
    movsd 16(%r13,%rax,8), %xmm6 # vL
    movsd 24(%r13,%rax,8), %xmm7 # wL
    movsd 32(%r13,%rax,8), %xmm8 # pL
    movsd 40(%r13,%rax,8), %xmm9 # gammaL
    movsd 48(%r13,%rax,8), %xmm10 # eL
    
    # Get right cell index (f) in range [-4, n+3]
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    
    # Load right cell primitives
    movsd 0(%r13,%rax,8), %xmm11 # rhoR
    movsd 8(%r13,%rax,8), %xmm12 # uR
    movsd 16(%r13,%rax,8), %xmm13 # vR
    movsd 24(%r13,%rax,8), %xmm14 # wR
    movsd 32(%r13,%rax,8), %xmm15 # pR
    movsd 40(%r13,%rax,8), %xmm0 # gammaR (use xmm0 for temp)
    movsd 48(%r13,%rax,8), %xmm1 # eR (use xmm1 for temp)
    
    # Store right state for later
    mov -200(%rbp), %rsi        # temp storage for gammaR
    movsd %xmm0, (%rsi)
    mov -208(%rbp), %rsi
    movsd %xmm1, (%rsi)
    
    # Check for tiny densities/pressures (step 3)
    movsd -48(%rbp), %xmm2      # load tiny
    movsd const_zero(%rip), %xmm3
    
    # Check if densities are in (0, tiny)
    ucomisd %xmm3, %xmm4
    jbe .skip_flux_at_face      # rhoL <= 0, use zero flux
    ucomisd %xmm2, %xmm4
    jae .check_rhoR
    
    # rhoL in (0, tiny)
    ucomisd %xmm3, %xmm4
    je .skip_flux_at_face       # Actually skip if exactly 0
    jmp .skip_flux_at_face
    
.check_rhoR:
    ucomisd %xmm3, %xmm11
    jbe .skip_flux_at_face
    ucomisd %xmm2, %xmm11
    jae .check_pres
    jmp .skip_flux_at_face
    
.check_pres:
    ucomisd %xmm3, %xmm8
    jbe .skip_flux_at_face
    ucomisd %xmm2, %xmm8
    jae .check_presR
    jmp .skip_flux_at_face
    
.check_presR:
    ucomisd %xmm3, %xmm15
    jbe .skip_flux_at_face
    ucomisd %xmm2, %xmm15
    jae .compute_flux_normal
    jmp .skip_flux_at_face
    
.skip_flux_at_face:
    # Initialize flux to zero and add viscosity only
    mov %r10, %rax
    imul $5, %rax
    
    pxor %xmm0, %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    movsd %xmm0, 8(%rbx,%rax,8)
    movsd %xmm0, 16(%rbx,%rax,8)
    movsd %xmm0, 24(%rbx,%rax,8)
    movsd %xmm0, 32(%rbx,%rax,8)
    
    # Add viscosity term
    jmp .add_viscosity_only
    
.compute_flux_normal:
    # Compute sound speeds
    movsd -200(%rbp), %xmm0     # gammaL in temp storage
    movsd 40(%r13, %rax, 8), %xmm0  # Actually gammaL at correct cell
    
    # Get gammaL properly - recompute cell offset
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $7, %rax
    movsd 40(%r13,%rax,8), %xmm0    # gammaL
    
    # Compute aL = sqrt(gammaL * pL / rhoL)
    movsd %xmm8, %xmm2         # pL
    mulsd %xmm0, %xmm2         # gammaL * pL
    divsd %xmm4, %xmm2         # / rhoL
    sqrtsd %xmm2, %xmm2        # aL = sqrt(...)
    
    # Get gammaR
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    movsd 40(%r13,%rax,8), %xmm0    # gammaR
    
    # Compute aR = sqrt(gammaR * pR / rhoR)
    movsd %xmm15, %xmm3        # pR
    mulsd %xmm0, %xmm3         # gammaR * pR
    divsd %xmm11, %xmm3        # / rhoR
    sqrtsd %xmm3, %xmm3        # aR = sqrt(...)
    
    # Compute SL = min(uL - aL, uR - aR)
    movsd %xmm5, %xmm0         # uL
    subsd %xmm2, %xmm0         # uL - aL
    movsd %xmm12, %xmm1        # uR
    subsd %xmm3, %xmm1         # uR - aR
    comisd %xmm1, %xmm0
    jle .sl_is_ul
    movsd %xmm1, %xmm0
.sl_is_ul:
    movsd %xmm0, -80(%rbp)      # SL
    
    # Compute SR = max(uL + aL, uR + aR)
    movsd %xmm5, %xmm0
    addsd %xmm2, %xmm0         # uL + aL
    movsd %xmm12, %xmm1
    addsd %xmm3, %xmm1         # uR + aR
    comisd %xmm1, %xmm0
    jge .sr_is_ul
    movsd %xmm1, %xmm0
.sr_is_ul:
    movsd %xmm0, -88(%rbp)      # SR
    
    # Compute conserved vectors
    # Left: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    # EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
    
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0         # uL^2
    movsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1         # vL^2
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1         # wL^2
    addsd %xmm1, %xmm0         # u^2+v^2+w^2
    movsd const_onehalf(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0         # 0.5 * rho * (u^2+v^2+w^2)
    addsd %xmm10, %xmm0        # + eL
    movsd %xmm0, -96(%rbp)      # EL
    
    # Similarly for right state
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
    movsd -208(%rbp), %xmm2     # eR stored earlier
    mulsd %xmm11, %xmm0        # 0.5 * rho * (u^2+v^2+w^2)
    addsd %xmm2, %xmm0         # + eR
    movsd %xmm0, -104(%rbp)     # ER
    
    # For simplicity, use simple averaging or left state for now
    # flux = rhoL * uL * [1, uL, vL, wL, (EL + pL)/rhoL]
    
    movsd %xmm4, %xmm0         # rhoL
    mulsd %xmm5, %xmm0         # rhoL * uL - mass flux
    
    mov %r10, %rax
    imul $5, %rax
    movsd %xmm0, 0(%rbx,%rax,8)    # flux[0]
    
    # x-momentum flux: rhoL*uL*uL + pL
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0         # rhoL*uL*uL
    addsd %xmm8, %xmm0         # + pL
    movsd %xmm0, 8(%rbx,%rax,8)
    
    # y-momentum flux: rhoL*uL*vL
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0         # rhoL*uL*vL
    movsd %xmm0, 16(%rbx,%rax,8)
    
    # z-momentum flux: rhoL*uL*wL
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0         # rhoL*uL*wL
    movsd %xmm0, 24(%rbx,%rax,8)
    
    # energy flux: (EL + pL)*uL
    movsd -96(%rbp), %xmm0     # EL
    addsd %xmm8, %xmm0         # EL + pL
    mulsd %xmm5, %xmm0         # * uL
    movsd %xmm0, 32(%rbx,%rax,8)
    
.add_viscosity_only:
    # Add artificial viscosity for face f
    movsd -72(%rbp), %xmm0     # cvisc
    movsd const_zero(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face               # if cvisc == 0, skip viscosity
    
    # nu = cvisc * max(uL - uR, 0)
    movsd %xmm5, %xmm1         # uL
    subsd %xmm12, %xmm1        # uL - uR
    movsd const_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jge .nu_is_diff
    movsd %xmm2, %xmm1         # nu = 0
.nu_is_diff:
    mulsd %xmm0, %xmm1         # nu = cvisc * (uL - uR)
    
    # Add nu * (conserved_L - conserved_R) to flux
    mov %r10, %rax
    imul $5, %rax
    
    # flux[0] += nu * (rhoL - rhoR)
    movsd 0(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2         # rhoL
    subsd %xmm11, %xmm2        # rhoL - rhoR
    mulsd %xmm1, %xmm2         # nu * (rhoL - rhoR)
    addsd %xmm2, %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    
    # flux[1] += nu * (rhoL*uL - rhoR*uR)
    movsd 8(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2         # rhoL*uL
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3        # rhoR*uR
    subsd %xmm3, %xmm2         # difference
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
    movsd -96(%rbp), %xmm2     # EL
    movsd -104(%rbp), %xmm3    # ER
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%rbx,%rax,8)
    
.next_face:
    add $1, %r10d
    jmp .face_loop
    
.face_done:
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
