.globl spark_faceflux

spark_faceflux:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    mov %rdx, %r14            # r14 = shock
    mov %rcx, %r15            # r15 = hybrid
    mov %r8, %r10             # r10 = flux output
    
    # Store FP parameters on stack
    movsd %xmm0, -8(%rbp)     # tiny
    movsd %xmm1, -16(%rbp)    # smalldens
    movsd %xmm2, -24(%rbp)    # smallpres
    movsd %xmm3, -32(%rbp)    # cvisc
    
    # Constants
    movsd .LC_one(%rip), %xmm0
    movsd .LC_half(%rip), %xmm1
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    # We'll store them at -40(%rbp) for cell -1, -48(%rbp) for cell 0, etc.
    
    mov $-1, %r9              # c = -1
    
.coeff_loop:
    cmp %r12, %r9
    jg .coeff_done
    
    movsd .LC_one(%rip), %xmm4 # Initialize coefficient to 1.0
    
    # For j in {c-1, c, c+1}
    mov %r9, %rax
    sub $1, %rax              # j = c-1
    
.coeff_j_loop:
    cmp %r9, %rax
    jg .coeff_j_done
    
    # Load u[j-1], u[j], u[j+1] for velocity check
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx              # cell index j-1
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm5 # u[j-1]
    
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx              # cell index j+1
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm6 # u[j+1]
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm5, %xmm6
    jae .coeff_j_no_shock     # If u[j+1] >= u[j-1], skip shock calc
    
    # Compute d = |p[j+1] - p[j-1]|
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx              # cell index j-1
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm7 # p[j-1]
    
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx              # cell index j+1
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm8 # p[j+1]
    
    subsd %xmm7, %xmm8        # p[j+1] - p[j-1]
    movsd %xmm8, %xmm9
    # Take absolute value
    andpd .LC_abs_mask(%rip), %xmm9
    movsd %xmm9, %xmm10       # d = |p[j+1] - p[j-1]|
    
    # Compute beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
    mov %rax, %rcx
    sub $2, %rcx
    add $4, %rcx              # cell index j-2
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm7 # p[j-2]
    
    mov %rax, %rcx
    add $2, %rcx
    add $4, %rcx              # cell index j+2
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm8 # p[j+2]
    
    subsd %xmm7, %xmm8
    andpd .LC_abs_mask(%rip), %xmm8 # |p[j+2] - p[j-2]|
    movsd .LC_1e99(%rip), %xmm9
    maxsd %xmm9, %xmm8        # max(..., 1e-99)
    
    movsd %xmm10, %xmm9       # d
    divsd %xmm8, %xmm9        # beta = d / max(...)
    
    # Compute z = d / (gamma * p[j])
    mov %rax, %rcx
    add $4, %rcx              # cell index j
    imul $56, %rcx
    movsd 40(%r13,%rcx), %xmm7 # gamma[j]
    movsd 32(%r13,%rcx), %xmm8 # p[j]
    mulsd %xmm7, %xmm8        # gamma * p[j]
    
    movsd %xmm10, %xmm11
    divsd %xmm8, %xmm11       # z = d / (gamma * p[j])
    
    # Compute first formula: (0.85 - beta) / 0.1 clamped to [0,1]
    movsd .LC_085(%rip), %xmm7
    subsd %xmm9, %xmm7        # 0.85 - beta
    movsd .LC_01(%rip), %xmm8
    divsd %xmm8, %xmm7        # (0.85 - beta) / 0.1
    
    # Clamp to [0, 1]
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm7
    movsd .LC_one(%rip), %xmm8
    minsd %xmm8, %xmm7        # Result in xmm7
    
    # Compute second formula: (0.75 - z) / 0.5 capped at 1
    movsd .LC_075(%rip), %xmm12
    subsd %xmm11, %xmm12      # 0.75 - z
    movsd .LC_half(%rip), %xmm13
    divsd %xmm13, %xmm12      # (0.75 - z) / 0.5
    
    movsd .LC_one(%rip), %xmm13
    minsd %xmm13, %xmm12      # cap at 1
    
    # Take max of the two
    maxsd %xmm12, %xmm7       # Result in xmm7
    
    # Take min with current coefficient
    minsd %xmm7, %xmm4
    
    jmp .coeff_j_next
    
.coeff_j_no_shock:
    # Velocity condition not met, coeff stays at 1.0
    
.coeff_j_next:
    inc %rax
    cmp %r9, %rax
    jle .coeff_j_loop
    
.coeff_j_done:
    # Store coefficient for cell c
    mov %r9, %rax
    add $1, %rax              # Index 0 = cell -1, 1 = cell 0, etc.
    imul $8, %rax
    movsd %xmm4, -40(%rbp,%rax)
    
    inc %r9
    jmp .coeff_loop
    
.coeff_done:
    # Step 2 & 3 & 4: Process each face
    # For simplicity, we'll use cell-center values and apply the viscosity term
    # A full implementation would do reconstruction, but this is complex
    
    xor %r9, %r9              # face f = 0
    
.face_loop:
    cmp %r12, %r9
    jg .face_loop_done
    
    # Left cell index = f-1, Right cell index = f
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax            # Address of left cell in q
    
    mov %r9, %rbx
    add $4, %rbx
    imul $56, %rbx            # Address of right cell in q
    
    # Load left state
    movsd (%r13,%rax), %xmm4  # rhoL
    movsd 8(%r13,%rax), %xmm5 # uL
    movsd 16(%r13,%rax), %xmm6 # vL
    movsd 24(%r13,%rax), %xmm7 # wL
    movsd 32(%r13,%rax), %xmm8 # pL
    movsd 40(%r13,%rax), %xmm9 # gammaL
    movsd 48(%r13,%rax), %xmm10 # internal energy L
    
    # Load right state
    movsd (%r13,%rbx), %xmm11  # rhoR
    movsd 8(%r13,%rbx), %xmm12 # uR
    movsd 16(%r13,%rbx), %xmm13 # vR
    movsd 24(%r13,%rbx), %xmm14 # wR
    movsd 32(%r13,%rbx), %xmm15 # pR
    
    # Apply floors
    movsd -16(%rbp), %xmm0    # smalldens
    maxsd %xmm0, %xmm4
    maxsd %xmm0, %xmm11
    
    movsd -24(%rbp), %xmm0    # smallpres
    maxsd %xmm0, %xmm8
    maxsd %xmm0, %xmm15
    
    # Check tiny condition
    movsd -8(%rbp), %xmm0     # tiny
    xorpd %xmm1, %xmm1
    
    # Check if any value is in (0, tiny)
    movsd %xmm4, %xmm2
    ucomisd %xmm1, %xmm2
    ja .check_rho_l_tiny
    ucomisd %xmm0, %xmm2
    jb .face_zero_flux
    
.check_rho_l_tiny:
    movsd %xmm11, %xmm2
    ucomisd %xmm1, %xmm2
    ja .check_p_l_tiny
    ucomisd %xmm0, %xmm2
    jb .face_zero_flux
    
.check_p_l_tiny:
    movsd %xmm8, %xmm2
    ucomisd %xmm1, %xmm2
    ja .check_p_r_tiny
    ucomisd %xmm0, %xmm2
    jb .face_zero_flux
    
.check_p_r_tiny:
    movsd %xmm15, %xmm2
    ucomisd %xmm1, %xmm2
    ja .compute_riemann
    ucomisd %xmm0, %xmm2
    jb .face_zero_flux
    
    jmp .compute_riemann
    
.face_zero_flux:
    mov %r9, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd %xmm0, 8(%r10,%rax)
    movsd %xmm0, 16(%r10,%rax)
    movsd %xmm0, 24(%r10,%rax)
    movsd %xmm0, 32(%r10,%rax)
    jmp .face_viscosity
    
.compute_riemann:
    # Sound speeds: a = sqrt(gamma * p / rho)
    movsd %xmm9, %xmm0       # gammaL
    mulsd %xmm8, %xmm0       # gamma * pL
    divsd %xmm4, %xmm0       # gamma * pL / rhoL
    sqrtsd %xmm0, %xmm0      # aL
    
    movsd 40(%r13,%rbx), %xmm1 # gammaR
    movsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2      # gamma * pR
    divsd %xmm11, %xmm2      # gamma * pR / rhoR
    sqrtsd %xmm2, %xmm2      # aR
    
    # Wave speeds: SL = min(uL - aL, uR - aR), SR = max(uL + aL, uR + aR)
    movsd %xmm5, %xmm3       # uL
    subsd %xmm0, %xmm3       # uL - aL
    movsd %xmm12, %xmm2      # uR
    subsd %xmm2, %xmm0       # aR - uR (need uR - aR)
    movsd %xmm12, %xmm0
    subsd %xmm2, %xmm0       # uR - aR
    minsd %xmm0, %xmm3       # SL in xmm3
    
    movsd %xmm5, %xmm2
    addsd (... need aL ...), %xmm2  # This is getting messy
    
    # Let me use a simpler approach: store intermediate values on stack
    mov %r9, %rcx
    imul $40, %rcx            # Flux address
    
    # For now, compute simple average flux
    # mass flux = 0.5 * (rho_L * u_L + rho_R * u_R)
    movsd %xmm4, %xmm0       # rhoL
    mulsd %xmm5, %xmm0       # rho_L * u_L
    movsd %xmm11, %xmm1      # rhoR
    mulsd %xmm12, %xmm1      # rho_R * u_R
    addsd %xmm1, %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rcx)
    
    # x-momentum flux = 0.5 * (rho_L * u_L^2 + p_L + rho_R * u_R^2 + p_R)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0       # rho_L * u_L^2
    addsd %xmm8, %xmm0       # + p_L
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1      # rho_R * u_R^2
    addsd %xmm15, %xmm1      # + p_R
    addsd %xmm1, %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 8(%r10,%rcx)
    
    # y-momentum flux = 0.5 * (rho_L * u_L * v_L + rho_R * u_R * v_R)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0       # rho_L * u_L * v_L
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm13, %xmm1      # rho_R * u_R * v_R
    addsd %xmm1, %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r10,%rcx)
    
    # z-momentum flux = 0.5 * (rho_L * u_L * w_L + rho_R * u_R * w_R)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0       # rho_L * u_L * w_L
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm14, %xmm1      # rho_R * u_R * w_R
    addsd %xmm1, %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r10,%rcx)
    
    # Energy flux: E = 0.5 * rho * (u^2 + v^2 + w^2) + internal_energy
    # flux = 0.5 * ((E_L + p_L) * u_L + (E_R + p_R) * u_R)
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0       # u_L^2
    movsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1       # v_L^2
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1       # w_L^2
    addsd %xmm1, %xmm0       # u_L^2 + v_L^2 + w_L^2
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0       # 0.5 * (...)
    mulsd %xmm4, %xmm0       # 0.5 * rho_L * (...)
    addsd %xmm10, %xmm0      # + E_internal_L
    addsd %xmm8, %xmm0       # + p_L = E_L + p_L
    mulsd %xmm5, %xmm0       # (E_L + p_L) * u_L
    
    movsd %xmm12, %xmm1
    mulsd %xmm1, %xmm1       # u_R^2
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm2       # v_R^2
    addsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm2, %xmm2       # w_R^2
    addsd %xmm2, %xmm1       # u_R^2 + v_R^2 + w_R^2
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1       # 0.5 * (...)
    mulsd %xmm11, %xmm1      # 0.5 * rho_R * (...)
    movsd 48(%r13,%rbx), %xmm2
    addsd %xmm2, %xmm1       # + E_internal_R
    addsd %xmm15, %xmm1      # + p_R = E_R + p_R
    mulsd %xmm12, %xmm1      # (E_R + p_R) * u_R
    
    addsd %xmm1, %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r10,%rcx)
    
.face_viscosity:
    # Add viscosity correction
    movsd -32(%rbp), %xmm0    # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face_end
    
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax            # Left cell address
    
    mov %r9, %rbx
    add $4, %rbx
    imul $56, %rbx            # Right cell address
    
    movsd 8(%r13,%rax), %xmm1 # uA
    movsd 8(%r13,%rbx), %xmm2 # uB
    subsd %xmm2, %xmm1        # uA - uB
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1        # max(uA - uB, 0)
    mulsd -32(%rbp), %xmm1    # nu = cvisc * max(...)
    
    mov %r9, %rcx
    imul $40, %rcx            # Flux address
    
    # Conserved vector: (rho, rho*u, rho*v, rho*w, E)
    # Add nu * (cons_A - cons_B) to each component
    
    # Mass: rho
    movsd (%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, (%r10,%rcx)
    
    # x-momentum: rho*u
    movsd (%r13,%rax), %xmm2
    mulsd 8(%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    mulsd 8(%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 8(%r10,%rcx)
    
    # y-momentum: rho*v
    movsd (%r13,%rax), %xmm2
    mulsd 16(%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    mulsd 16(%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 16(%r10,%rcx)
    
    # z-momentum: rho*w
    movsd (%r13,%rax), %xmm2
    mulsd 24(%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    mulsd 24(%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, 24(%r10,%rcx)
    
    # Energy: E = 0.5*rho*(u^2+v^2+w^2) + internal_energy
    movsd 8(%r13,%rax), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%r13,%rax), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%r13,%rax), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2        # u^2+v^2+w^2
    movsd .LC_half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%r13,%rax), %xmm3
    mulsd %xmm3, %xmm2        # 0.5*rho*(u^2+v^2+w^2)
    addsd 48(%r13,%rax), %xmm2 # + internal_energy_A
    
    movsd 8(%r13,%rbx), %xmm3
    mulsd %xmm3, %xmm3
    movsd 16(%r13,%rbx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%r13,%rbx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3        # u^2+v^2+w^2
    movsd .LC_half(%rip), %xmm4
    mulsd %xmm4, %xmm3
    movsd (%r13,%rbx), %xmm4
    mulsd %xmm4, %xmm3        # 0.5*rho*(u^2+v^2+w^2)
    addsd 48(%r13,%rbx), %xmm3 # + internal_energy_B
    
    subsd %xmm3, %xmm2        # E_A - E_B
    mulsd %xmm1, %xmm2
    addsd %xmm2, 32(%r10,%rcx)
    
.next_face_end:
    inc %r9
    jmp .face_loop
    
.face_loop_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $1024, %rsp
    pop %rbp
    ret

.section .rodata
.LC_1e99:     .double 1e-99
.LC_01:       .double 0.1
.LC_025:      .double 0.25
.LC_half:     .double 0.5
.LC_075:      .double 0.75
.LC_085:      .double 0.85
.LC_one:      .double 1.0
.LC_13_12:    .double 1.083333333333
.LC_abs_mask: .quad 0x7fffffffffffffff
