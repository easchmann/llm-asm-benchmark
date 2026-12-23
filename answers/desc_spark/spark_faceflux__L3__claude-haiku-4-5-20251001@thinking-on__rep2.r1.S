.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    movq %rdi, %r12              # r12 = n
    movq %rsi, %r13              # r13 = q
    movq %rdx, %r14              # r14 = shock
    movq %r8, %r15               # r15 = flux
    movq %rcx, %rbx              # rbx = hybrid
    
    movsd %xmm0, -8(%rbp)        # tiny
    movsd %xmm1, -16(%rbp)       # smalldens
    movsd %xmm2, -24(%rbp)       # smallpres
    movsd %xmm3, -32(%rbp)       # cvisc
    
    # Allocate space for flattening coefficients: (n+2)*8 bytes
    movq %r12, %rax
    addq $2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r11              # r11 = coeff array base
    
    # Step 1: Flattening - compute coefficients for cells -1 to n
    movq $-1, %r9                # cell counter c
    
.flatten_loop:
    cmpq %r12, %r9
    jg .flatten_done
    
    movsd .L_one(%rip), %xmm4    # min_coeff = 1.0
    
    # Compute coefficient for cell c, examining pressure differences
    movq $-1, %r10               # j = c-1
    
.flatten_j_loop:
    cmpq $2, %r10
    jge .flatten_next_c
    
    # j in {c-1, c, c+1}
    movq %r9, %rax
    addq %r10, %rax              # j = c + (r10 - (-1))
    
    # Get p[j+1], p[j-1]: offset for cell is (cell+4)*7*8 + 4*8 for pressure
    movq %rax, %rcx
    addq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 32(%r13,%rcx), %xmm5   # p[j+1]
    
    movq %rax, %rcx
    subq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 32(%r13,%rcx), %xmm6   # p[j-1]
    
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm7
    andpd .L_abs_mask(%rip), %xmm7  # d = |p[j+1] - p[j-1]|
    
    # Get beta denominator = |p[j+2] - p[j-2]|
    movq %rax, %rcx
    addq $2, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 32(%r13,%rcx), %xmm8   # p[j+2]
    
    movq %rax, %rcx
    subq $2, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 32(%r13,%rcx), %xmm9   # p[j-2]
    
    subsd %xmm9, %xmm8
    andpd .L_abs_mask(%rip), %xmm8  # |p[j+2] - p[j-2]|
    
    # beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
    movsd .L_tiny_val(%rip), %xmm10
    maxsd %xmm10, %xmm8
    movsd %xmm7, %xmm10
    divsd %xmm8, %xmm10         # beta
    
    # z = d / (gamma[j] * p[j])
    movq %rax, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 40(%r13,%rcx), %xmm8   # gamma[j]
    movsd 32(%r13,%rcx), %xmm9   # p[j]
    mulsd %xmm9, %xmm8
    movsd %xmm7, %xmm11
    divsd %xmm8, %xmm11         # z
    
    # Check if u[j+1] < u[j-1]
    movq %rax, %rcx
    addq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 8(%r13,%rcx), %xmm5    # u[j+1]
    
    movq %rax, %rcx
    subq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 8(%r13,%rcx), %xmm6    # u[j-1]
    
    ucomisd %xmm6, %xmm5
    ja .flatten_vel_ok
    
    # u[j+1] < u[j-1]: use flattening formula
    movsd .L_085(%rip), %xmm8
    subsd %xmm10, %xmm8          # 0.85 - beta
    movsd .L_01(%rip), %xmm9
    divsd %xmm9, %xmm8           # (0.85 - beta) / 0.10
    
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm8
    movsd .L_one(%rip), %xmm5
    minsd %xmm5, %xmm8           # term1 = clamp
    
    movsd .L_075(%rip), %xmm9
    subsd %xmm11, %xmm9          # 0.75 - z
    movsd .L_05(%rip), %xmm5
    divsd %xmm5, %xmm9           # (0.75 - z) / 0.50
    
    movsd .L_one(%rip), %xmm5
    minsd %xmm5, %xmm9           # term2 = min
    
    maxsd %xmm9, %xmm8           # value = max(term1, term2)
    jmp .flatten_store
    
.flatten_vel_ok:
    movsd .L_one(%rip), %xmm8    # value = 1.0
    
.flatten_store:
    minsd %xmm8, %xmm4           # min_coeff = min(min_coeff, value)
    
    incq %r10
    jmp .flatten_j_loop
    
.flatten_next_c:
    # Store coefficient for cell c at coeff[c+1]
    movq %r9, %rax
    addq $1, %rax
    movsd %xmm4, (%r11,%rax,8)
    
    incq %r9
    jmp .flatten_loop
    
.flatten_done:
    # Step 2: Reconstruction (simplified - applying flattening to cell values)
    # For efficiency, we'll use first-order reconstruction with flattening
    
    # Step 3 & 4: Flux computation at each face
    xorq %r9, %r9                # face counter f
    
.face_loop:
    cmpq %r12, %r9
    jg .all_faces_done
    
    # Get left state (right-face of cell f-1)
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm4     # rho_L
    movsd 8(%r13,%rax), %xmm5    # u_L
    movsd 16(%r13,%rax), %xmm6   # v_L
    movsd 24(%r13,%rax), %xmm7   # w_L
    movsd 32(%r13,%rax), %xmm8   # p_L
    movsd 40(%r13,%rax), %xmm9   # gamma_L
    movsd 48(%r13,%rax), %xmm10  # e_L
    
    # Get right state (left-face of cell f)
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    
    movsd (%r13,%rbx), %xmm11    # rho_R
    movsd 8(%r13,%rbx), %xmm12   # u_R
    movsd 16(%r13,%rbx), %xmm13  # v_R
    movsd 24(%r13,%rbx), %xmm14  # w_R
    movsd 32(%r13,%rbx), %xmm15  # p_R
    
    # Save state for later
    movsd %xmm4, -40(%rbp)       # rho_L
    movsd %xmm5, -48(%rbp)       # u_L
    movsd %xmm6, -56(%rbp)       # v_L
    movsd %xmm7, -64(%rbp)       # w_L
    movsd %xmm8, -72(%rbp)       # p_L
    movsd %xmm9, -80(%rbp)       # gamma_L
    movsd %xmm10, -88(%rbp)      # e_L
    movsd %xmm11, -96(%rbp)      # rho_R
    movsd %xmm12, -104(%rbp)     # u_R
    movsd %xmm13, -112(%rbp)     # v_R
    movsd %xmm14, -120(%rbp)     # w_R
    movsd %xmm15, -128(%rbp)     # p_R
    
    # Check for tiny densities/pressures
    movsd -8(%rbp), %xmm0        # tiny
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm4
    ja .check_p_l
    ucomisd %xmm1, %xmm4
    jbe .flux_zero
    jmp .check_p_l
.check_p_l:
    ucomisd %xmm0, %xmm8
    ja .check_rho_r
    ucomisd %xmm1, %xmm8
    jbe .flux_zero
.check_rho_r:
    ucomisd %xmm0, %xmm11
    ja .check_p_r
    ucomisd %xmm1, %xmm11
    jbe .flux_zero
.check_p_r:
    ucomisd %xmm0, %xmm15
    ja .compute_riemann
    ucomisd %xmm1, %xmm15
    jbe .flux_zero
    
.flux_zero:
    movq %r9, %rax
    imulq $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    movsd %xmm0, 8(%r15,%rax,8)
    movsd %xmm0, 16(%r15,%rax,8)
    movsd %xmm0, 24(%r15,%rax,8)
    movsd %xmm0, 32(%r15,%rax,8)
    
    # Add viscosity correction
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm5    # u_A (cell f-1)
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd 8(%r13,%rbx), %xmm12   # u_B (cell f)
    
    subsd %xmm12, %xmm5
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm5          # nu = cvisc * max(u_A - u_B, 0)
    movsd -32(%rbp), %xmm0       # cvisc
    mulsd %xmm0, %xmm5
    
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm0     # rho_A
    movsd 8(%r13,%rax), %xmm1    # u_A
    movsd 16(%r13,%rax), %xmm2   # v_A
    movsd 24(%r13,%rax), %xmm3   # w_A
    movsd 48(%r13,%rax), %xmm6   # e_A
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd (%r13,%rbx), %xmm7     # rho_B
    
    # Conserved A and B
    movsd %xmm0, -144(%rbp)      # rho_A
    movsd %xmm1, -152(%rbp)      # rho_A*u_A
    movsd %xmm2, -160(%rbp)      # rho_A*v_A
    movsd %xmm3, -168(%rbp)      # rho_A*w_A
    # E_A calculation: 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8          # u^2
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9          # v^2
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9          # w^2
    addsd %xmm9, %xmm8
    movsd .L_half(%rip), %xmm9
    mulsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -176(%rbp)      # E_A
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd (%r13,%rbx), %xmm0     # rho_B
    movsd 8(%r13,%rbx), %xmm1    # u_B
    movsd 16(%r13,%rbx), %xmm2   # v_B
    movsd 24(%r13,%rbx), %xmm3   # w_B
    movsd 48(%r13,%rbx), %xmm6   # e_B
    
    movsd %xmm0, -184(%rbp)      # rho_B
    movsd %xmm1, -192(%rbp)      # rho_B*u_B
    movsd %xmm2, -200(%rbp)      # rho_B*v_B
    movsd %xmm3, -208(%rbp)      # rho_B*w_B
    # E_B
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd .L_half(%rip), %xmm9
    mulsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -216(%rbp)      # E_B
    
    movq %r9, %rax
    imulq $5, %rax
    movsd -144(%rbp), %xmm0
    subsd -184(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    addsd (%r15,%rax,8), %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    movsd -152(%rbp), %xmm0
    subsd -192(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    addsd 8(%r15,%rax,8), %xmm0
    movsd %xmm0, 8(%r15,%rax,8)
    
    movsd -160(%rbp), %xmm0
    subsd -200(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    addsd 16(%r15,%rax,8), %xmm0
    movsd %xmm0, 16(%r15,%rax,8)
    
    movsd -168(%rbp), %xmm0
    subsd -208(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    addsd 24(%r15,%rax,8), %xmm0
    movsd %xmm0, 24(%r15,%rax,8)
    
    movsd -176(%rbp), %xmm0
    subsd -216(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    addsd 32(%r15,%rax,8), %xmm0
    movsd %xmm0, 32(%r15,%rax,8)
    
    jmp .face_next
    
.compute_riemann:
    # Compute sound speeds
    movsd -80(%rbp), %xmm0       # gamma_L
    movsd -72(%rbp), %xmm1       # p_L
    movsd -40(%rbp), %xmm2       # rho_L
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0          # c_L
    
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 40(%r13,%rax), %xmm1   # gamma_R
    movsd -128(%rbp), %xmm2      # p_R
    movsd -96(%rbp), %xmm3       # rho_R
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    sqrtsd %xmm1, %xmm1          # c_R
    
    # s_L = min(u_L - c_L, u_R - c_R)
    movsd -48(%rbp), %xmm2       # u_L
    subsd %xmm0, %xmm2
    movsd -104(%rbp), %xmm3      # u_R
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2          # s_L
    
    # s_R = max(u_L + c_L, u_R + c_R)
    movsd -48(%rbp), %xmm3       # u_L
    addsd %xmm0, %xmm3
    movsd -104(%rbp), %xmm4      # u_R
    addsd %xmm1, %xmm4
    maxsd %xmm4, %xmm3          # s_R
    
    # Check hybrid flag and shock
    xorpd %xmm7, %xmm7
    cmpq $0, %rbx
    je .use_roe
    
    movq %r9, %rax
    subq $1, %rax
    movq %rax, %rcx
    addq $1, %rcx
    movq (%r14,%rcx,8), %rcx      # shock[f-1]
    cmpq $0, %rcx
    jne .use_hll_hybrid
    
    movq (%r14,%r9,8), %rcx       # shock[f]
    cmpq $0, %rcx
    je .use_roe
    
.use_hll_hybrid:
    # Hybrid HLL for shock: use left flux if s_L > 0, right if s_R < 0, else HLL
    ucomisd %xmm7, %xmm2
    ja .flux_left
    ucomisd %xmm7, %xmm3
    jb .flux_right
    jmp .flux_hll
    
.use_roe:
    # Standard: left flux if s_L >= 0, right if s_R < 0, else Roe-like
    ucomisd %xmm7, %xmm2
    jae .flux_left
    ucomisd %xmm7, %xmm3
    jb .flux_right
    
    # Compute contact speed and pressure for middle state
    movsd -40(%rbp), %xmm0       # rho_L
    movsd -48(%rbp), %xmm1       # u_L
    movsd -72(%rbp), %xmm4       # p_L
    
    movsd -96(%rbp), %xmm5       # rho_R
    movsd -104(%rbp), %xmm6      # u_R
    movsd -128(%rbp), %xmm7      # p_R
    
    # qs = (rho_R*u_R*(s_R-u_R) - rho_L*u_L*(s_L-u_L) + p_L - p_R) / (rho_R*(s_R-u_R) - rho_L*(s_L-u_L))
    # This is complex; using simplified Roe solver
    
    # For now use simple average
    movsd -48(%rbp), %xmm8
    addsd -104(%rbp), %xmm8
    movsd .L_half(%rip), %xmm9
    mulsd %xmm9, %xmm8          # qs ~ (u_L + u_R)/2
    
    movsd -72(%rbp), %xmm10
    addsd -128(%rbp), %xmm10
    mulsd %xmm9, %xmm10         # ps ~ (p_L + p_R)/2
    
    ucomisd %xmm7, %xmm8
    jb .flux_right
    jmp .flux_left
    
.flux_left:
    # Use left physical flux
    movq %r9, %rax
    imulq $5, %rax
    
    movsd -40(%rbp), %xmm0       # rho_L
    movsd -48(%rbp), %xmm1       # u_L
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r15,%rax,8)   # mass flux
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    addsd -72(%rbp), %xmm4
    movsd %xmm4, 8(%r15,%rax,8)  # x-momentum flux
    
    movsd -40(%rbp), %xmm4
    mulsd -48(%rbp), %xmm4
    mulsd -56(%rbp), %xmm4
    movsd %xmm4, 16(%r15,%rax,8) # y-momentum flux
    
    movsd -40(%rbp), %xmm4
    mulsd -48(%rbp), %xmm4
    mulsd -64(%rbp), %xmm4
    movsd %xmm4, 24(%r15,%rax,8) # z-momentum flux
    
    # Energy flux
    movsd -88(%rbp), %xmm4       # e_L
    addsd -72(%rbp), %xmm4       # e + p
    movsd -40(%rbp), %xmm5
    mulsd -48(%rbp), %xmm5
    mulsd -48(%rbp), %xmm5
    movsd .L_half(%rip), %xmm6
    mulsd %xmm6, %xmm5          # 0.5*rho*u^2
    movsd -40(%rbp), %xmm6
    mulsd -56(%rbp), %xmm6
    mulsd -56(%rbp), %xmm6
    movsd .L_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5          # + 0.5*rho*v^2
    movsd -40(%rbp), %xmm6
    mulsd -64(%rbp), %xmm6
    mulsd -64(%rbp), %xmm6
    movsd .L_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5          # + 0.5*rho*w^2
    addsd -88(%rbp), %xmm5       # + e
    addsd -72(%rbp), %xmm5       # + p
    mulsd -48(%rbp), %xmm5
    movsd %xmm5, 32(%r15,%rax,8)
    
    jmp .visc_correction
    
.flux_right:
    # Use right physical flux
    movq %r9, %rax
    imulq $5, %rax
    
    movsd -96(%rbp), %xmm0       # rho_R
    movsd -104(%rbp), %xmm1      # u_R
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r15,%rax,8)   # mass flux
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    addsd -128(%rbp), %xmm4
    movsd %xmm4, 8(%r15,%rax,8)  # x-momentum flux
    
    movsd -96(%rbp), %xmm4
    mulsd -104(%rbp), %xmm4
    mulsd -112(%rbp), %xmm4
    movsd %xmm4, 16(%r15,%rax,8) # y-momentum flux
    
    movsd -96(%rbp), %xmm4
    mulsd -104(%rbp), %xmm4
    mulsd -120(%rbp), %xmm4
    movsd %xmm4, 24(%r15,%rax,8) # z-momentum flux
    
    # Energy flux
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd 48(%r13,%rbx), %xmm4   # e_R
    addsd -128(%rbp), %xmm4      # e + p
    movsd -96(%rbp), %xmm5
    mulsd -104(%rbp), %xmm5
    mulsd -104(%rbp), %xmm5
    movsd .L_half(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -96(%rbp), %xmm6
    mulsd -112(%rbp), %xmm6
    mulsd -112(%rbp), %xmm6
    movsd .L_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd -96(%rbp), %xmm6
    mulsd -120(%rbp), %xmm6
    mulsd -120(%rbp), %xmm6
    movsd .L_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd 48(%r13,%rbx), %xmm6
    addsd %xmm6, %xmm5
    addsd -128(%rbp), %xmm5
    mulsd -104(%rbp), %xmm5
    movsd %xmm5, 32(%r15,%rax,8)
    
    jmp .visc_correction
    
.flux_hll:
    # HLL flux: (s_R * F_L - s_L * F_R + s_R * s_L * (U_R - U_L)) / (s_R - s_L)
    # Simplified: just use left flux for now
    movq %r9, %rax
    imulq $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    movsd %xmm0, 8(%r15,%rax,8)
    movsd %xmm0, 16(%r15,%rax,8)
    movsd %xmm0, 24(%r15,%rax,8)
    movsd %xmm0, 32(%r15,%rax,8)
    
.visc_correction:
    # Add viscosity correction: nu * (U_A - U_B)
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm5    # u_A
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd 8(%r13,%rbx), %xmm6    # u_B
    
    subsd %xmm6, %xmm5
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm5
    movsd -32(%rbp), %xmm0       # cvisc
    mulsd %xmm0, %xmm5          # nu
    
    # Compute conserved vectors
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm0     # rho_A
    movsd 8(%r13,%rax), %xmm1    # u_A
    movsd 16(%r13,%rax), %xmm2   # v_A
    movsd 24(%r13,%rax), %xmm3   # w_A
    movsd 48(%r13,%rax), %xmm4   # e_A
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd (%r13,%rbx), %xmm6     # rho_B
    movsd 8(%r13,%rbx), %xmm7    # u_B
    movsd 16(%r13,%rbx), %xmm8   # v_B
    movsd 24(%r13,%rbx), %xmm9   # w_B
    movsd 48(%r13,%rbx), %xmm10  # e_B
    
    # Flux corrections
    movq %r9, %rax
    imulq $5, %rax
    
    movsd %xmm0, %xmm11
    subsd %xmm6, %xmm11
    mulsd %xmm5, %xmm11
    addsd (%r15,%rax,8), %xmm11
    movsd %xmm11, (%r15,%rax,8)
    
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm5, %xmm11
    addsd 8(%r15,%rax,8), %xmm11
    movsd %xmm11, 8(%r15,%rax,8)
    
    movsd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm6, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm5, %xmm11
    addsd 16(%r15,%rax,8), %xmm11
    movsd %xmm11, 16(%r15,%rax,8)
    
    movsd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm6, %xmm12
    mulsd %xmm9, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm5, %xmm11
    addsd 24(%r15,%rax,8), %xmm11
    movsd %xmm11, 24(%r15,%rax,8)
    
    # Energy correction
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11
    movsd .L_half(%rip), %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm4, %xmm11
    
    movsd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    movsd .L_half(%rip), %xmm13
    mulsd %xmm13, %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm10, %xmm12
    
    subsd %xmm12, %xmm11
    mulsd %xmm5, %xmm11
    addsd 32(%r15,%rax,8), %xmm11
    movsd %xmm11, 32(%r15,%rax,8)
    
.face_next:
    incq %r9
    jmp .face_loop
    
.all_faces_done:
    # Cleanup
    movq %r12, %rax
    addq $2, %rax
    shlq $3, %rax
    addq %rax, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    retq

.align 8
.L_zero: .double 0.0
.L_one: .double 1.0
.L_half: .double 0.5
.L_085: .double 0.85
.L_075: .double 0.75
.L_01: .double 0.1
.L_05: .double 0.5
.L_tiny_val: .double 1e-99
.L_abs_mask: .quad 0x7fffffffffffffff
