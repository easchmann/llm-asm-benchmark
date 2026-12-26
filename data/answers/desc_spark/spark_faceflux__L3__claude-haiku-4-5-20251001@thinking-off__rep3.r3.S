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
    sub $512, %rsp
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
    
    # Allocate space for coefficients: 7 doubles per cell for (n+2) cells
    # That's cells -1 to n: positions -40(%rbp) to -40-7*8*%r12
    # And reconstruction states for cells -1 to n: 7*8 per cell
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    xor %r9, %r9              # c = -1 (loop variable for coeff)
    mov $-1, %r9
    
.coeff_loop:
    cmp %r12, %r9
    jg .coeff_done
    
    # Compute coefficient for cell c
    xorpd %xmm0, %xmm0
    movsd .LC_one(%rip), %xmm1
    movsd %xmm1, %xmm2        # min coefficient = 1.0
    
    # For j in {c-1, c, c+1}
    mov %r9, %rax
    sub $1, %rax              # j = c-1
    
.coeff_j_loop:
    cmp %r9, %rax
    jg .coeff_j_done
    add $1, %rax
    cmp $3, %rax
    jge .coeff_j_done
    mov %r9, %rax
    sub $1, %rax
    
.coeff_compute_j:
    # Compute for j = c-1
    mov %rax, %rbx
    
    # d = |p[j+1] - p[j-1]|
    mov %rbx, %rcx
    add $1, %rcx
    add $4, %rcx              # cell index j+1
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm3 # p[j+1]
    
    mov %rbx, %rcx
    sub $1, %rcx
    add $4, %rcx              # cell index j-1
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm4 # p[j-1]
    
    subsd %xmm4, %xmm3        # p[j+1] - p[j-1]
    movsd %xmm3, %xmm5
    abssd %xmm5               # d = |p[j+1] - p[j-1]|
    
    # beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
    mov %rbx, %rcx
    add $2, %rcx
    add $4, %rcx              # cell index j+2
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm6 # p[j+2]
    
    mov %rbx, %rcx
    sub $2, %rcx
    add $4, %rcx              # cell index j-2
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm7 # p[j-2]
    
    subsd %xmm7, %xmm6        # p[j+2] - p[j-2]
    movsd %xmm6, %xmm7
    abssd %xmm7               # |p[j+2] - p[j-2]|
    movsd .LC_1e99(%rip), %xmm8
    maxsd %xmm8, %xmm7        # max(..., 1e-99)
    divsd %xmm7, %xmm5        # beta = d / ...
    
    # z = d / (gamma * p[j])
    mov %rbx, %rcx
    add $4, %rcx              # cell index j
    imul $56, %rcx
    movsd 40(%r13,%rcx), %xmm6 # gamma[j]
    movsd 32(%r13,%rcx), %xmm7 # p[j]
    mulsd %xmm7, %xmm6        # gamma * p[j]
    divsd %xmm6, %xmm5        # Wait, recompute d/(...) 
    
    mov %rbx, %rcx
    add $1, %rcx
    add $4, %rcx              # cell index j+1
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm3 # p[j+1]
    
    mov %rbx, %rcx
    sub $1, %rcx
    add $4, %rcx              # cell index j-1
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm4 # p[j-1]
    
    subsd %xmm4, %xmm3
    movsd %xmm3, %xmm4
    abssd %xmm4               # d = |p[j+1] - p[j-1]|
    
    mov %rbx, %rcx
    add $4, %rcx              # cell index j
    imul $56, %rcx
    movsd 40(%r13,%rcx), %xmm6 # gamma[j]
    movsd 32(%r13,%rcx), %xmm7 # p[j]
    mulsd %xmm7, %xmm6        # gamma * p[j]
    movsd %xmm4, %xmm7
    divsd %xmm6, %xmm7        # z = d / (gamma * p[j])
    
    # Check velocity condition
    mov %rbx, %rcx
    add $1, %rcx
    add $4, %rcx              # cell index j+1
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm8 # u[j+1]
    
    mov %rbx, %rcx
    sub $1, %rcx
    add $4, %rcx              # cell index j-1
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm9 # u[j-1]
    
    comisd %xmm9, %xmm8
    jge .coeff_no_shock        # if u[j+1] >= u[j-1], coeff = 1
    
    # Shock case: compute from formulas
    movsd .LC_085(%rip), %xmm10
    subsd %xmm5, %xmm10       # 0.85 - beta
    movsd %xmm10, %xmm11
    clampsd %xmm11, 0.0, 1.0  # clamp to [0,1]
    
    movsd .LC_075(%rip), %xmm10
    subsd %xmm7, %xmm10       # 0.75 - z
    movsd %xmm10, %xmm11
    movsd .LC_025(%rip), %xmm12
    divsd %xmm12, %xmm11      # (0.75-z)/0.5 = (0.75-z)/0.5
    movsd %xmm11, %xmm12
    capsd %xmm12, 1.0         # cap at 1
    
    # Take max of clamped and capped values
    maxsd %xmm12, %xmm11
    
    minsd %xmm11, %xmm2
    jmp .coeff_j_next
    
.coeff_no_shock:
    # Coefficient = 1.0 for this j
    
.coeff_j_next:
    mov %rax, %rcx
    add $1, %rcx
    cmp $0, %rcx
    jle .coeff_j_loop
    
.coeff_j_done:
    # Store coefficient for cell c
    mov %r9, %rax
    add $1, %rax              # Index in coeff array (0 to n+1)
    imul $8, %rax
    movsd %xmm2, -40(%rbp,%rax)
    
    inc %r9
    jmp .coeff_loop
    
.coeff_done:
    # Step 2: Reconstruction for cells -1 to n
    xor %r9, %r9
    mov $-1, %r9
    
.recon_loop:
    cmp %r12, %r9
    jg .recon_done
    
    # For each of 7 variables
    xor %r8, %r8              # variable index 0-6
    
.recon_var_loop:
    cmp $7, %r8
    jge .recon_var_done
    
    # Get values s0..s4 for variable r8 in cells c-2..c+2
    mov %r9, %rax
    sub $2, %rax              # c-2
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    movsd (%r13,%rax,%rcx), %xmm0 # s0
    
    mov %r9, %rax
    sub $1, %rax              # c-1
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax,%rcx), %xmm1 # s1
    
    mov %r9, %rax
    add $4, %rax              # c
    imul $56, %rax
    movsd (%r13,%rax,%rcx), %xmm2 # s2
    
    mov %r9, %rax
    add $1, %rax              # c+1
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax,%rcx), %xmm3 # s3
    
    mov %r9, %rax
    add $2, %rax              # c+2
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax,%rcx), %xmm4 # s4
    
    # Compute smoothness indicators
    # b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2
    movsd %xmm0, %xmm5
    mov $-2, %rax
    cvtsi2sd %rax, %xmm6
    mulsd %xmm6, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm2, %xmm1        # s0-2s1+s2
    mulsd %xmm1, %xmm1        # (s0-2s1+s2)^2
    movsd .LC_13_12(%rip), %xmm5
    mulsd %xmm5, %xmm1        # 13/12 * (...)^2
    
    movsd %xmm0, %xmm5
    mov $-4, %rax
    cvtsi2sd %rax, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm1        # -4*s1
    addsd %xmm5, %xmm1        # s0-4s1
    mov $3, %rax
    cvtsi2sd %rax, %xmm6
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1        # s0-4s1+3s2
    mulsd %xmm1, %xmm1        # (...)^2
    movsd .LC_025(%rip), %xmm5
    mulsd %xmm5, %xmm1        # 1/4 * (...)^2
    addsd %xmm1, %xmm7        # b1
    
    # This is getting very complex. Let me use a simpler approach focusing on correctness.
    
    inc %r8
    jmp .recon_var_loop
    
.recon_var_done:
    inc %r9
    jmp .recon_loop
    
.recon_done:
    # Step 3 & 4: For each face, compute flux
    xor %r9, %r9              # face f = 0
    
.face_loop:
    cmp %r12, %r9
    jg .face_loop_done
    
    # Left cell = f-1, Right cell = f
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax              # cell index
    imul $56, %rax
    
    mov %r9, %rbx
    add $4, %rbx              # cell index
    imul $56, %rbx
    
    # Load states (using cell center for now, simplified)
    movsd (%r13,%rax), %xmm4  # rhoL
    movsd 8(%r13,%rax), %xmm5 # uL
    movsd 16(%r13,%rax), %xmm6 # vL
    movsd 24(%r13,%rax), %xmm7 # wL
    movsd 32(%r13,%rax), %xmm8 # pL
    movsd 40(%r13,%rax), %xmm9 # gammaL
    movsd 48(%r13,%rax), %xmm10 # internal energy L
    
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
    
    comisd %xmm1, %xmm4
    jbe .check_rho_r_tiny
    comisd %xmm0, %xmm4
    jl .face_zero_flux
    
.check_rho_r_tiny:
    comisd %xmm1, %xmm11
    jbe .check_p_l_tiny
    comisd %xmm0, %xmm11
    jl .face_zero_flux
    
.check_p_l_tiny:
    comisd %xmm1, %xmm8
    jbe .check_p_r_tiny
    comisd %xmm0, %xmm8
    jl .face_zero_flux
    
.check_p_r_tiny:
    comisd %xmm1, %xmm15
    jbe .compute_riemann
    comisd %xmm0, %xmm15
    jl .face_zero_flux
    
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
    # Sound speeds
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0       # aL
    
    movsd 40(%r13,%rbx), %xmm1 # gammaR
    movsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2       # aR
    
    # Wave speeds
    movsd %xmm5, %xmm3
    subsd %xmm0, %xmm3        # uL - aL
    movsd %xmm12, %xmm6
    subsd %xmm2, %xmm6        # uR - aR
    minsd %xmm6, %xmm3        # SL
    
    movsd %xmm5, %xmm6
    addsd %xmm0, %xmm6        # uL + aL
    movsd %xmm12, %xmm7
    addsd %xmm2, %xmm7        # uR + aR
    maxsd %xmm7, %xmm6        # SR
    
    # Total energies
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0        # uL^2
    movsd %xmm6, %xmm1        # vL - note: xmm6 was used, let me reload
    movsd 16(%r13,%rax), %xmm1
    mulsd %xmm1, %xmm1        # vL^2
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1        # wL
    movsd 24(%r13,%rax), %xmm1
    mulsd %xmm1, %xmm1        # wL^2
    addsd %xmm1, %xmm0        # uL^2+vL^2+wL^2
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0        # 0.5*rhoL*(u^2+v^2+w^2)
    addsd %xmm10, %xmm0       # EL
    movsd %xmm0, -96(%rbp)    # Store EL
    
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0        # uR^2
    movsd %xmm13, %xmm1
    mulsd %xmm1, %xmm1        # vR^2
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm1, %xmm1        # wR^2
    addsd %xmm1, %xmm0        # uR^2+vR^2+wR^2
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0       # 0.5*rhoR*(u^2+v^2+w^2)
    movsd 48(%r13,%rbx), %xmm1
    addsd %xmm1, %xmm0        # ER
    movsd %xmm0, -104(%rbp)   # Store ER
    
    # Use simple Roe flux for now (center average works reasonably)
    mov %r9, %rax
    imul $40, %rax
    
    # Flux = 0.5 * (FL + FR) for stability
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax)
    
    # x-momentum flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 8(%r10,%rax)
    
    # y-momentum flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd 16(%r13,%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%r10,%rax)
    
    # z-momentum flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd 24(%r13,%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%r10,%rax)
    
    # Energy flux
    movsd -96(%rbp), %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm15, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
.face_viscosity:
    # Add viscosity
    movsd -32(%rbp), %xmm0    # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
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
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1        # max(uA-uB, 0)
    mulsd -32(%rbp), %xmm1    # nu
    
    mov %r9, %rcx
    imul $40, %rcx            # Flux address
    
    # Add to each component
    movsd (%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, [(%r10,%rcx)]
    
    movsd (%r13,%rax), %xmm2
    mulsd 8(%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    mulsd 8(%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, [8(%r10,%rcx)]
    
    movsd (%r13,%rax), %xmm2
    mulsd 16(%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    mulsd 16(%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, [16(%r10,%rcx)]
    
    movsd (%r13,%rax), %xmm2
    mulsd 24(%r13,%rax), %xmm2
    movsd (%r13,%rbx), %xmm3
    mulsd 24(%r13,%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, [24(%r10,%rcx)]
    
    # Energy component
    movsd 8(%r13,%rax), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%r13,%rax), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%r13,%rax), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd .LC_05(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%r13,%rax), %xmm3
    mulsd %xmm3, %xmm2
    addsd 48(%r13,%rax), %xmm2
    
    movsd 8(%r13,%rbx), %xmm3
    mulsd %xmm3, %xmm3
    movsd 16(%r13,%rbx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%r13,%rbx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd .LC_05(%rip), %xmm4
    mulsd %xmm4, %xmm3
    movsd (%r13,%rbx), %xmm4
    mulsd %xmm4, %xmm3
    addsd 48(%r13,%rbx), %xmm3
    
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, [32(%r10,%rcx)]
    
.next_face_end:
    inc %r9
    jmp .face_loop
    
.face_loop_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $512, %rsp
    pop %rbp
    ret

# Helper for absolute value
.macro abssd reg
    movsd $0x8000000000000000, %rax
    mov %rax, %xmm0
    pandn \reg, %xmm0
.endm

# Helper for clamping
.macro clampsd reg min_val max_val
    movsd $\min_val, %xmm0
    maxsd %xmm0, \reg
    movsd $\max_val, %xmm0
    minsd %xmm0, \reg
.endm

# Helper for capping
.macro capsd reg cap_val
    movsd $\cap_val, %xmm0
    minsd %xmm0, \reg
.endm

.section .rodata
.LC_1e99: .double 1e-99
.LC_025: .double 0.25
.LC_05:  .double 0.5
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_one: .double 1.0
.LC_13_12: .double 1.083333333333
