.section .rodata
.align 8
const_half: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx              # Save rbx (callee-saved)
    subq $504, %rsp         # Allocate stack space (504 mod 16 = 8, gives 16-byte alignment)
    
    # Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    movq %rsi, -8(%rbp)     # qm
    movq %rdx, -16(%rbp)    # qp
    movq %rcx, -24(%rbp)    # shock
    movsd %xmm0, -32(%rbp)  # tiny
    movq %r8, -40(%rbp)     # hybrid
    movq %r9, -48(%rbp)     # flux
    movq %rdi, -56(%rbp)    # n
    
    # Precompute 0.5
    movsd const_half(%rip), %xmm0
    movsd %xmm0, -64(%rbp)
    
    xorq %rbx, %rbx         # f = 0 (loop counter)
    
.Lface_loop:
    movq -56(%rbp), %r8
    cmpq %r8, %rbx
    jg .Ldone               # if f > n, done
    
    # Calculate offsets: 7 doubles per state, 8 bytes per double
    movq %rbx, %rax
    imulq $56, %rax         # 7*8 = 56 bytes per state index
    
    movq %rbx, %rcx
    addq $1, %rcx
    imulq $56, %rcx         # for f+1
    
    # Load left state from qp[7*f]
    movq -16(%rbp), %rsi
    addq %rax, %rsi
    movsd 0(%rsi), %xmm0
    movsd %xmm0, -72(%rbp)  # rho_L
    movsd 8(%rsi), %xmm0
    movsd %xmm0, -80(%rbp)  # u_L
    movsd 16(%rsi), %xmm0
    movsd %xmm0, -88(%rbp)  # v_L
    movsd 24(%rsi), %xmm0
    movsd %xmm0, -96(%rbp)  # w_L
    movsd 32(%rsi), %xmm0
    movsd %xmm0, -104(%rbp) # p_L
    movsd 40(%rsi), %xmm0
    movsd %xmm0, -112(%rbp) # gamma_L
    movsd 48(%rsi), %xmm0
    movsd %xmm0, -120(%rbp) # E_int_L
    
    # Load right state from qm[7*(f+1)]
    movq -8(%rbp), %rsi
    addq %rcx, %rsi
    movsd 0(%rsi), %xmm0
    movsd %xmm0, -128(%rbp) # rho_R
    movsd 8(%rsi), %xmm0
    movsd %xmm0, -136(%rbp) # u_R
    movsd 16(%rsi), %xmm0
    movsd %xmm0, -144(%rbp) # v_R
    movsd 24(%rsi), %xmm0
    movsd %xmm0, -152(%rbp) # w_R
    movsd 32(%rsi), %xmm0
    movsd %xmm0, -160(%rbp) # p_R
    movsd 40(%rsi), %xmm0
    movsd %xmm0, -168(%rbp) # gamma_R
    movsd 48(%rsi), %xmm0
    movsd %xmm0, -176(%rbp) # E_int_R
    
    # Check tiny condition: all densities and pressures must be positive and >= tiny
    movsd -32(%rbp), %xmm0  # tiny
    xorpd %xmm1, %xmm1
    
    movsd -72(%rbp), %xmm2  # rho_L
    comisd %xmm1, %xmm2
    jbe .Lfill_zero
    comisd %xmm0, %xmm2
    jb .Lfill_zero
    
    movsd -128(%rbp), %xmm2 # rho_R
    comisd %xmm1, %xmm2
    jbe .Lfill_zero
    comisd %xmm0, %xmm2
    jb .Lfill_zero
    
    movsd -104(%rbp), %xmm2 # p_L
    comisd %xmm1, %xmm2
    jbe .Lfill_zero
    comisd %xmm0, %xmm2
    jb .Lfill_zero
    
    movsd -160(%rbp), %xmm2 # p_R
    comisd %xmm1, %xmm2
    jbe .Lfill_zero
    comisd %xmm0, %xmm2
    jb .Lfill_zero
    
    # Compute sound speeds: a = sqrt(gamma * p / rho)
    movsd -112(%rbp), %xmm0 # gamma_L
    movsd -104(%rbp), %xmm1 # p_L
    mulsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1  # rho_L
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -184(%rbp) # a_L
    
    movsd -168(%rbp), %xmm0 # gamma_R
    movsd -160(%rbp), %xmm1 # p_R
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1 # rho_R
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -192(%rbp) # a_R
    
    # Compute wave speeds: SL = min(u_L - a_L, u_R - a_R)
    movsd -80(%rbp), %xmm0  # u_L
    movsd -184(%rbp), %xmm1 # a_L
    subsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1 # u_R
    movsd -192(%rbp), %xmm2 # a_R
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jle .Lsl_is_xmm0
    movsd %xmm1, %xmm0
.Lsl_is_xmm0:
    movsd %xmm0, -200(%rbp) # SL
    
    # SR = max(u_L + a_L, u_R + a_R)
    movsd -80(%rbp), %xmm0  # u_L
    movsd -184(%rbp), %xmm1 # a_L
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1 # u_R
    movsd -192(%rbp), %xmm2 # a_R
    addsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jge .Lsr_is_xmm0
    movsd %xmm1, %xmm0
.Lsr_is_xmm0:
    movsd %xmm0, -208(%rbp) # SR
    
    # Compute total energies E = 0.5 * rho * (u^2 + v^2 + w^2) + E_int
    movsd -80(%rbp), %xmm0  # u_L
    mulsd %xmm0, %xmm0
    movsd -88(%rbp), %xmm1  # v_L
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1  # w_L
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -72(%rbp), %xmm0
    movsd -64(%rbp), %xmm1  # 0.5
    mulsd %xmm1, %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -216(%rbp) # E_L
    
    movsd -136(%rbp), %xmm0 # u_R
    mulsd %xmm0, %xmm0
    movsd -144(%rbp), %xmm1 # v_R
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1 # w_R
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -128(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd -176(%rbp), %xmm0
    movsd %xmm0, -224(%rbp) # E_R
    
    # Compute conserved vectors: U = (rho, rho*u, rho*v, rho*w, E)
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -232(%rbp) # U_L[0]
    movsd -80(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -240(%rbp) # U_L[1]
    movsd -88(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -248(%rbp) # U_L[2]
    movsd -96(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -256(%rbp) # U_L[3]
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -264(%rbp) # U_L[4]
    
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -272(%rbp) # U_R[0]
    movsd -136(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd %xmm0, -280(%rbp) # U_R[1]
    movsd -144(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd %xmm0, -288(%rbp) # U_R[2]
    movsd -152(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd %xmm0, -296(%rbp) # U_R[3]
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -304(%rbp) # U_R[4]
    
    # Compute physical fluxes: F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd -240(%rbp), %xmm0 # rho_L*u_L
    movsd %xmm0, -312(%rbp) # F_L[0]
    movsd -240(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp) # F_L[1]
    movsd -240(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp) # F_L[2]
    movsd -240(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp) # F_L[3]
    movsd -216(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp) # F_L[4]
    
    movsd -280(%rbp), %xmm0 # rho_R*u_R
    movsd %xmm0, -352(%rbp) # F_R[0]
    movsd -280(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp) # F_R[1]
    movsd -280(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp) # F_R[2]
    movsd -280(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp) # F_R[3]
    movsd -224(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp) # F_R[4]
    
    # Check HLLE vs HLLC
    movq -40(%rbp), %r8
    cmpq $0, %r8
    je .Luse_hllc
    
    # Check shock flags: shock[f] or shock[f+1]
    movq -24(%rbp), %rsi    # shock pointer
    movq %rbx, %rax
    imulq $8, %rax          # f * 8
    
    movq (%rsi, %rax), %r8  # shock[f]
    cmpq $1, %r8
    je .Luse_hlle
    
    movq 8(%rsi, %rax), %r8 # shock[f+1]
    cmpq $1, %r8
    je .Luse_hlle
    
.Luse_hllc:
    # HLLC Riemann solver
    movsd -200(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_left_flux
    
    # SL < 0: compute contact speed and pressure
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd -200(%rbp), %xmm0 # SL
    movsd -80(%rbp), %xmm1  # u_L
    subsd %xmm1, %xmm0      # SL - u_L
    
    movsd -208(%rbp), %xmm1 # SR
    movsd -136(%rbp), %xmm2 # u_R
    subsd %xmm2, %xmm1      # SR - u_R
    
    # Denominator: rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd -128(%rbp), %xmm2 # rho_R
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3      # rho_R*(SR-uR)
    
    movsd -72(%rbp), %xmm2  # rho_L
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4      # rho_L*(SL-uL)
    
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5      # denominator
    
    # Numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movsd -136(%rbp), %xmm2 # u_R
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6      # u_R*(SR-uR)
    movsd -128(%rbp), %xmm2 # rho_R
    mulsd %xmm2, %xmm6      # rho_R*u_R*(SR-uR)
    
    movsd -80(%rbp), %xmm2  # u_L
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7      # u_L*(SL-uL)
    movsd -72(%rbp), %xmm2  # rho_L
    mulsd %xmm2, %xmm7      # rho_L*u_L*(SL-uL)
    
    subsd %xmm7, %xmm6      # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd -104(%rbp), %xmm2 # p_L
    addsd %xmm2, %xmm6
    movsd -160(%rbp), %xmm2 # p_R
    subsd %xmm2, %xmm6      # numerator
    
    divsd %xmm5, %xmm6      # qs
    movsd %xmm6, -392(%rbp)
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd -392(%rbp), %xmm0 # qs
    movsd -80(%rbp), %xmm1  # u_L
    subsd %xmm1, %xmm0      # qs - u_L
    
    movsd -200(%rbp), %xmm1 # SL
    movsd -80(%rbp), %xmm2  # u_L
    subsd %xmm2, %xmm1      # SL - u_L
    
    mulsd %xmm1, %xmm0      # (qs - u_L) * (SL - u_L)
    movsd -72(%rbp), %xmm1  # rho_L
    mulsd %xmm1, %xmm0      # rho_L * ...
    movsd -104(%rbp), %xmm1 # p_L
    addsd %xmm1, %xmm0
    movsd %xmm0, -400(%rbp) # ps
    
    # Determine which side to use
    movsd -392(%rbp), %xmm0 # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .Lqs_negative
    
    # qs >= 0: use left side
    jmp .Lhllc_left_side
    
.Lqs_negative:
    movsd -208(%rbp), %xmm0 # SR
    comisd %xmm1, %xmm0
    jl .Lhllc_right_flux
    
    # qs < 0 and SR >= 0: use right side
    jmp .Lhllc_right_side
    
.Lhllc_left_side:
    # Use left side for star state
    # r = (SL - u_L) / (SL - qs)
    movsd -200(%rbp), %xmm0 # SL
    movsd -80(%rbp), %xmm1  # u_L
    subsd %xmm1, %xmm0      # SL - u_L
    
    movsd -200(%rbp), %xmm1 # SL
    movsd -392(%rbp), %xmm2 # qs
    subsd %xmm2, %xmm1      # SL - qs
    
    divsd %xmm1, %xmm0      # r
    movsd %xmm0, -408(%rbp)
    
    # Compute flux = F_L + SL * (U* - U_L)
    movq %rbx, %rax
    imulq $40, %rax
    movq -48(%rbp), %rcx    # flux pointer
    
    # U*[0] = rho_L * r
    movsd -232(%rbp), %xmm0 # U_L[0] = rho_L
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0      # rho_L * r
    
    movsd -200(%rbp), %xmm1 # SL
    movsd -232(%rbp), %xmm2 # U_L[0]
    subsd %xmm2, %xmm0      # * - U_L[0]
    mulsd %xmm1, %xmm0      # SL * (... )
    movsd -312(%rbp), %xmm1 # F_L[0]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %rax)
    
    # U*[1] = rho_L * r * qs
    movsd -72(%rbp), %xmm0  # rho_L
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0      # rho_L * r
    movsd -392(%rbp), %xmm1 # qs
    mulsd %xmm1, %xmm0      # * qs
    
    movsd -240(%rbp), %xmm1 # U_L[1]
    subsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1 # SL
    mulsd %xmm1, %xmm0
    movsd -320(%rbp), %xmm1 # F_L[1]
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx, %rax)
    
    # U*[2] = rho_L * v_L * r
    movsd -88(%rbp), %xmm0  # v_L
    movsd -72(%rbp), %xmm1  # rho_L
    mulsd %xmm1, %xmm0      # rho_L * v_L
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0      # * r
    
    movsd -248(%rbp), %xmm1 # U_L[2]
    subsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1 # SL
    mulsd %xmm1, %xmm0
    movsd -328(%rbp), %xmm1 # F_L[2]
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rcx, %rax)
    
    # U*[3] = rho_L * w_L * r
    movsd -96(%rbp), %xmm0  # w_L
    movsd -72(%rbp), %xmm1  # rho_L
    mulsd %xmm1, %xmm0
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0
    
    movsd -256(%rbp), %xmm1 # U_L[3]
    subsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1 # SL
    mulsd %xmm1, %xmm0
    movsd -336(%rbp), %xmm1 # F_L[3]
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rcx, %rax)
    
    # U*[4] = E_L*r + (ps*qs - p_L*u_L)/(SL - qs)
    movsd -216(%rbp), %xmm0 # E_L
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0      # E_L * r
    
    movsd -400(%rbp), %xmm1 # ps
    movsd -392(%rbp), %xmm2 # qs
    mulsd %xmm2, %xmm1      # ps * qs
    
    movsd -104(%rbp), %xmm2 # p_L
    movsd -80(%rbp), %xmm3  # u_L
    mulsd %xmm3, %xmm2      # p_L * u_L
    
    subsd %xmm2, %xmm1      # ps*qs - p_L*u_L
    
    movsd -200(%rbp), %xmm2 # SL
    movsd -392(%rbp), %xmm3 # qs
    subsd %xmm3, %xmm2      # SL - qs
    
    divsd %xmm2, %xmm1      # / (SL - qs)
    addsd %xmm1, %xmm0      # + E_L*r
    
    movsd -264(%rbp), %xmm1 # U_L[4]
    subsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1 # SL
    mulsd %xmm1, %xmm0
    movsd -344(%rbp), %xmm1 # F_L[4]
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx, %rax)
    
    jmp .Lnext_face
    
.Lhllc_right_side:
    # Use right side for star state
    # r = (SR - u_R) / (SR - qs)
    movsd -208(%rbp), %xmm0 # SR
    movsd -136(%rbp), %xmm1 # u_R
    subsd %xmm1, %xmm0      # SR - u_R
    
    movsd -208(%rbp), %xmm1 # SR
    movsd -392(%rbp), %xmm2 # qs
    subsd %xmm2, %xmm1      # SR - qs
    
    divsd %xmm1, %xmm0      # r
    movsd %xmm0, -408(%rbp)
    
    # Compute flux = F_R + SR * (U* - U_R)
    movq %rbx, %rax
    imulq $40, %rax
    movq -48(%rbp), %rcx    # flux pointer
    
    # U*[0] = rho_R * r
    movsd -272(%rbp), %xmm0 # U_R[0] = rho_R
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0
    
    movsd -208(%rbp), %xmm1 # SR
    movsd -272(%rbp), %xmm2 # U_R[0]
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd -352(%rbp), %xmm1 # F_R[0]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %rax)
    
    # U*[1] = rho_R * r * qs
    movsd -128(%rbp), %xmm0 # rho_R
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0
    movsd -392(%rbp), %xmm1 # qs
    mulsd %xmm1, %xmm0
    
    movsd -280(%rbp), %xmm1 # U_R[1]
    subsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1 # SR
    mulsd %xmm1, %xmm0
    movsd -360(%rbp), %xmm1 # F_R[1]
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx, %rax)
    
    # U*[2] = rho_R * v_R * r
    movsd -144(%rbp), %xmm0 # v_R
    movsd -128(%rbp), %xmm1 # rho_R
    mulsd %xmm1, %xmm0
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0
    
    movsd -288(%rbp), %xmm1 # U_R[2]
    subsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1 # SR
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1 # F_R[2]
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rcx, %rax)
    
    # U*[3] = rho_R * w_R * r
    movsd -152(%rbp), %xmm0 # w_R
    movsd -128(%rbp), %xmm1 # rho_R
    mulsd %xmm1, %xmm0
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0
    
    movsd -296(%rbp), %xmm1 # U_R[3]
    subsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1 # SR
    mulsd %xmm1, %xmm0
    movsd -376(%rbp), %xmm1 # F_R[3]
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rcx, %rax)
    
    # U*[4] = E_R*r + (ps*qs - p_R*u_R)/(SR - qs)
    movsd -224(%rbp), %xmm0 # E_R
    movsd -408(%rbp), %xmm1 # r
    mulsd %xmm1, %xmm0
    
    movsd -400(%rbp), %xmm1 # ps
    movsd -392(%rbp), %xmm2 # qs
    mulsd %xmm2, %xmm1
    
    movsd -160(%rbp), %xmm2 # p_R
    movsd -136(%rbp), %xmm3 # u_R
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -208(%rbp), %xmm2 # SR
    movsd -392(%rbp), %xmm3 # qs
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -304(%rbp), %xmm1 # U_R[4]
    subsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1 # SR
    mulsd %xmm1, %xmm0
    movsd -384(%rbp), %xmm1 # F_R[4]
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx, %rax)
    
    jmp .Lnext_face
    
.Lhllc_left_flux:
    movq %rbx, %rax
    imulq $40, %rax
    movq -48(%rbp), %rcx
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%rcx, %rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 8(%rcx, %rax)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 16(%rcx, %rax)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 24(%rcx, %rax)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 32(%rcx, %rax)
    
    jmp .Lnext_face
    
.Luse_hlle:
    movsd -200(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .Lhllc_left_flux     # if SL > 0, use left flux
    
    movsd -208(%rbp), %xmm0 # SR
    comisd %xmm1, %xmm0
    jl .Lhllc_right_flux    # if SR < 0, use right flux
    
    # HLLE: (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movq %rbx, %rax
    imulq $40, %rax
    movq -48(%rbp), %rcx
    
    movsd -200(%rbp), %xmm6 # SL
    movsd -208(%rbp), %xmm7 # SR
    
    # Component 0
    movsd -312(%rbp), %xmm0 # F_L[0]
    mulsd %xmm7, %xmm0
    movsd -352(%rbp), %xmm1 # F_R[0]
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -232(%rbp), %xmm1 # U_L[0]
    movsd -272(%rbp), %xmm2 # U_R[0]
    subsd %xmm1, %xmm2
    movsd %xmm7, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd %xmm7, %xmm1
    subsd %xmm6, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %rax)
    
    # Component 1
    movsd -320(%rbp), %xmm0
    mulsd %xmm7, %xmm0
    movsd -360(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -240(%rbp), %xmm1
    movsd -280(%rbp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm7, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd %xmm7, %xmm1
    subsd %xmm6, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx, %rax)
    
    # Component 2
    movsd -328(%rbp), %xmm0
    mulsd %xmm7, %xmm0
    movsd -368(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -248(%rbp), %xmm1
    movsd -288(%rbp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm7, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd %xmm7, %xmm1
    subsd %xmm6, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%rcx, %rax)
    
    # Component 3
    movsd -336(%rbp), %xmm0
    mulsd %xmm7, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -256(%rbp), %xmm1
    movsd -296(%rbp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm7, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd %xmm7, %xmm1
    subsd %xmm6, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%rcx, %rax)
    
    # Component 4
    movsd -344(%rbp), %xmm0
    mulsd %xmm7, %xmm0
    movsd -384(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -264(%rbp), %xmm1
    movsd -304(%rbp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm7, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd %xmm7, %xmm1
    subsd %xmm6, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx, %rax)
    
    jmp .Lnext_face
    
.Lhllc_right_flux:
    movq %rbx, %rax
    imulq $40, %rax
    movq -48(%rbp), %rcx
    
    movsd -352(%rbp), %xmm0
    movsd %xmm0, (%rcx, %rax)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 8(%rcx, %rax)
    movsd -368(%rbp), %xmm0
    movsd %xmm0, 16(%rcx, %rax)
    movsd -376(%rbp), %xmm0
    movsd %xmm0, 24(%rcx, %rax)
    movsd -384(%rbp), %xmm0
    movsd %xmm0, 32(%rcx, %rax)
    
    jmp .Lnext_face
    
.Lfill_zero:
    xorpd %xmm0, %xmm0
    movq %rbx, %rax
    imulq $40, %rax
    movq -48(%rbp), %rcx
    
    movsd %xmm0, (%rcx, %rax)
    movsd %xmm0, 8(%rcx, %rax)
    movsd %xmm0, 16(%rcx, %rax)
    movsd %xmm0, 24(%rcx, %rax)
    movsd %xmm0, 32(%rcx, %rax)
    
.Lnext_face:
    incq %rbx
    jmp .Lface_loop
    
.Ldone:
    addq $504, %rsp
    popq %rbx               # Restore rbx
    popq %rbp
    ret
