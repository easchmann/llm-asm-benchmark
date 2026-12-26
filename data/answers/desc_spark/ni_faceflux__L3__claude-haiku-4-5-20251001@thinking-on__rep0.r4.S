.globl ni_faceflux

ni_faceflux:
    # System V AMD64 ABI:
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # r8=flux
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $320, %rsp          # allocate local space
    
    movq %rdi, %r10          # r10 = n
    movq %rsi, %r11          # r11 = q
    movq %rdx, %r12          # r12 = shock
    movq %rcx, %r13          # r13 = hybrid
    movq %r8, %r14           # r14 = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate lambda array for (-1 to n): (n+2) * 8 bytes
    movq %r10, %rax
    addq $2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r15          # r15 = lambda array
    
    # Initialize lambda (simplified: all 1.0)
    movsd .LC_one(%rip), %xmm0
    movq %r10, %rcx
    addq $2, %rcx
    xorq %rax, %rax
.Linit_lambda:
    cmpq %rcx, %rax
    jge .Llambda_done
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Linit_lambda
.Llambda_done:
    
    # Main face loop: f from 0 to n
    xorq %r9, %r9            # r9 = face index
    
.Lface_loop:
    cmpq %r10, %r9
    jg .Lfaces_done
    
    # Left cell index: f-1, stored at q[(f-1+3)*7] = q[(f+2)*7]
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax          # 7 * 8 bytes
    
    # Right cell index: f, stored at q[(f+3)*7]
    movq %r9, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    # Load left cell state (use cell values, not reconstructed)
    movsd (%r11,%rax), %xmm4    # rho_L
    movsd 8(%r11,%rax), %xmm5   # u_L
    movsd 16(%r11,%rax), %xmm6  # v_L
    movsd 24(%r11,%rax), %xmm7  # w_L
    movsd 32(%r11,%rax), %xmm8  # p_L
    movsd 40(%r11,%rax), %xmm9  # gamma_L
    movsd 48(%r11,%rax), %xmm10 # e_L
    
    # Load right cell state
    movsd (%r11,%rcx), %xmm11   # rho_R
    movsd 8(%r11,%rcx), %xmm12  # u_R
    movsd 16(%r11,%rcx), %xmm13 # v_R
    movsd 24(%r11,%rcx), %xmm0
    movsd %xmm0, -40(%rbp)      # w_R
    movsd 32(%r11,%rcx), %xmm0
    movsd %xmm0, -48(%rbp)      # p_R
    movsd 40(%r11,%rcx), %xmm0
    movsd %xmm0, -56(%rbp)      # gamma_R
    movsd 48(%r11,%rcx), %xmm0
    movsd %xmm0, -64(%rbp)      # e_R
    
    # Check if minimum density or pressure is below tiny
    movsd -8(%rbp), %xmm0       # tiny
    
    movsd %xmm4, %xmm1
    minsd %xmm11, %xmm1         # min(rho_L, rho_R)
    comisd %xmm0, %xmm1
    jb .Lzero_flux_at_face
    
    movsd %xmm8, %xmm1
    movsd -48(%rbp), %xmm2      # p_R
    minsd %xmm2, %xmm1          # min(p_L, p_R)
    comisd %xmm0, %xmm1
    jb .Lzero_flux_at_face
    
    # Compute sound speeds
    # a_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -72(%rbp)      # a_L
    
    # a_R = sqrt(gamma_R * p_R / rho_R)
    movsd -56(%rbp), %xmm1      # gamma_R
    movsd -48(%rbp), %xmm2      # p_R
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    divsd %xmm11, %xmm3
    sqrtsd %xmm3, %xmm3
    movsd %xmm3, -80(%rbp)      # a_R
    
    # Wave speeds: SL = min(u_L - a_L, u_R - a_R)
    movsd -72(%rbp), %xmm0      # a_L
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1          # u_L - a_L
    
    movsd -80(%rbp), %xmm0      # a_R
    movsd %xmm12, %xmm2
    subsd %xmm0, %xmm2          # u_R - a_R
    
    movsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, -88(%rbp)      # SL
    
    # SR = max(u_L + a_L, u_R + a_R)
    movsd -72(%rbp), %xmm0      # a_L
    movsd %xmm5, %xmm1
    addsd %xmm0, %xmm1          # u_L + a_L
    
    movsd -80(%rbp), %xmm0      # a_R
    movsd %xmm12, %xmm2
    addsd %xmm0, %xmm2          # u_R + a_R
    
    movsd %xmm1, %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, -96(%rbp)      # SR
    
    # Decide which state to use
    movsd -88(%rbp), %xmm0      # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1         # compare 0 with SL
    jbe .Luse_left_riemann
    
    movsd -96(%rbp), %xmm0      # SR
    comisd %xmm0, %xmm1         # compare SR with 0
    jge .Luse_right_riemann
    
    # Use HLLC for subsonic case
    jmp .Lcompute_hllc_flux
    
.Luse_left_riemann:
    # Use left physical flux
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8              # flux[5*f]
    
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax
    
    movsd (%r11,%rax), %xmm0    # rho_L
    movsd 8(%r11,%rax), %xmm1   # u_L
    movsd 16(%r11,%rax), %xmm2  # v_L
    movsd 24(%r11,%rax), %xmm3  # w_L
    movsd 32(%r11,%rax), %xmm4  # p_L
    movsd 48(%r11,%rax), %xmm5  # e_L
    
    jmp .Lcompute_flux_physical
    
.Luse_right_riemann:
    # Use right physical flux
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8              # flux[5*f]
    
    movq %r9, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    movsd (%r11,%rcx), %xmm0    # rho_R
    movsd 8(%r11,%rcx), %xmm1   # u_R
    movsd 16(%r11,%rcx), %xmm2  # v_R
    movsd 24(%r11,%rcx), %xmm3  # w_R
    movsd 32(%r11,%rcx), %xmm4  # p_R
    movsd 48(%r11,%rcx), %xmm5  # e_R
    
    jmp .Lcompute_flux_physical
    
.Lcompute_flux_physical:
    # rho_u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r8)
    
    # rho_u^2 + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r8)
    
    # rho_uv
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%r8)
    
    # rho_uw
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%r8)
    
    # (e+p)*u
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%r8)
    
    jmp .Lcompute_viscosity
    
.Lcompute_hllc_flux:
    # mL = rho_L * (SL - u_L)
    movsd -88(%rbp), %xmm0      # SL
    movsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -104(%rbp)     # mL
    
    # mR = rho_R * (SR - u_R)
    movsd -96(%rbp), %xmm0      # SR
    movsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, -112(%rbp)     # mR
    
    # qs = (mR*u_R - mL*u_L + p_L - p_R) / (mR - mL)
    movsd -112(%rbp), %xmm0     # mR
    mulsd %xmm12, %xmm0         # mR * u_R
    movsd -104(%rbp), %xmm1     # mL
    movsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1          # mL * u_L
    subsd %xmm1, %xmm0
    movsd %xmm8, %xmm1          # p_L
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1      # p_R
    subsd %xmm1, %xmm0
    
    movsd -112(%rbp), %xmm1     # mR
    movsd -104(%rbp), %xmm2     # mL
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)     # qs
    
    # ps = mL * (qs - u_L) + p_L
    movsd -104(%rbp), %xmm0     # mL
    movsd -120(%rbp), %xmm1     # qs
    movsd %xmm5, %xmm2          # u_L
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm8, %xmm1          # p_L
    addsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)     # ps
    
    # Use left or right based on qs
    movsd -120(%rbp), %xmm0     # qs
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1         # compare 0 with qs
    jle .Luse_right_hllc        # if qs < 0, use right
    
    # Use left with S = SL
    movsd -88(%rbp), %xmm0      # S = SL
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax
    
    movsd (%r11,%rax), %xmm1    # rho_L
    movsd 8(%r11,%rax), %xmm2   # u_L
    movsd 16(%r11,%rax), %xmm3  # v_L
    movsd 24(%r11,%rax), %xmm4  # w_L
    movsd 32(%r11,%rax), %xmm5  # p_L
    movsd 48(%r11,%rax), %xmm6  # e_L
    
    jmp .Lcompute_star_flux
    
.Luse_right_hllc:
    # Use right with S = SR
    movsd -96(%rbp), %xmm0      # S = SR
    movq %r9, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    movsd (%r11,%rcx), %xmm1    # rho_R
    movsd 8(%r11,%rcx), %xmm2   # u_R
    movsd 16(%r11,%rcx), %xmm3  # v_R
    movsd 24(%r11,%rcx), %xmm4  # w_R
    movsd 32(%r11,%rcx), %xmm5  # p_R
    movsd 48(%r11,%rcx), %xmm6  # e_R
    
    jmp .Lcompute_star_flux
    
.Lcompute_star_flux:
    # rho1 = rho * (S - u) / (S - qs)
    movsd %xmm0, %xmm7
    subsd %xmm2, %xmm7          # S - u
    movsd -120(%rbp), %xmm8     # qs
    movsd %xmm0, %xmm9
    subsd %xmm8, %xmm9          # S - qs
    movsd %xmm1, %xmm10
    mulsd %xmm7, %xmm10         # rho * (S - u)
    divsd %xmm9, %xmm10         # rho1
    
    # Compute physical flux (simplified)
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8
    
    movsd %xmm10, %xmm7
    mulsd -120(%rbp), %xmm7     # rho1 * qs
    movsd %xmm7, (%r8)
    
    movsd %xmm10, %xmm7
    movsd -120(%rbp), %xmm8
    movsd %xmm8, %xmm7
    mulsd %xmm8, %xmm7          # qs^2
    mulsd %xmm10, %xmm7
    movsd -128(%rbp), %xmm8     # ps
    addsd %xmm8, %xmm7
    movsd %xmm7, 8(%r8)
    
    movsd %xmm10, %xmm7
    movsd -120(%rbp), %xmm8
    mulsd %xmm3, %xmm8          # qs * v
    mulsd %xmm8, %xmm7
    movsd %xmm7, 16(%r8)
    
    movsd %xmm10, %xmm7
    movsd -120(%rbp), %xmm8
    mulsd %xmm4, %xmm8          # qs * w
    mulsd %xmm8, %xmm7
    movsd %xmm7, 24(%r8)
    
    movsd %xmm6, %xmm7
    movsd -128(%rbp), %xmm8     # ps
    addsd %xmm8, %xmm7
    movsd -120(%rbp), %xmm8     # qs
    mulsd %xmm8, %xmm7
    movsd %xmm7, 32(%r8)
    
    jmp .Lcompute_viscosity
    
.Lcompute_viscosity:
    # If cvisc is nonzero, add viscous flux
    movsd -32(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    je .Lnext_face
    
    # nu = max(u_A - u_B, 0) * cvisc
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax             # offset to cell A (f-1)
    
    movq %r9, %rcx
    addq $3, %rcx
    imulq $56, %rcx             # offset to cell B (f)
    
    movsd 8(%r11,%rax), %xmm1   # u_A
    movsd 8(%r11,%rcx), %xmm2   # u_B
    subsd %xmm2, %xmm1          # u_A - u_B
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1          # max(u_A - u_B, 0)
    movsd -32(%rbp), %xmm2      # cvisc
    mulsd %xmm2, %xmm1          # nu
    
    # flux address
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8              # flux[5*f]
    
    # Component 0: mass
    movsd (%r11,%rax), %xmm2    # rho_A
    movsd (%r11,%rcx), %xmm3    # rho_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8)
    
    # Component 1: x-momentum
    movsd (%r11,%rax), %xmm2    # rho_A
    movsd 8(%r11,%rax), %xmm3   # u_A
    mulsd %xmm3, %xmm2          # rho_A*u_A
    movsd (%r11,%rcx), %xmm3    # rho_B
    movsd 8(%r11,%rcx), %xmm4   # u_B
    mulsd %xmm4, %xmm3          # rho_B*u_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 8(%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%r8)
    
    # Component 2: y-momentum
    movsd (%r11,%rax), %xmm2    # rho_A
    movsd 16(%r11,%rax), %xmm3  # v_A
    mulsd %xmm3, %xmm2          # rho_A*v_A
    movsd (%r11,%rcx), %xmm3    # rho_B
    movsd 16(%r11,%rcx), %xmm4  # v_B
    mulsd %xmm4, %xmm3          # rho_B*v_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 16(%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%r8)
    
    # Component 3: z-momentum
    movsd (%r11,%rax), %xmm2    # rho_A
    movsd 24(%r11,%rax), %xmm3  # w_A
    mulsd %xmm3, %xmm2          # rho_A*w_A
    movsd (%r11,%rcx), %xmm3    # rho_B
    movsd 24(%r11,%rcx), %xmm4  # w_B
    mulsd %xmm4, %xmm3          # rho_B*w_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 24(%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%r8)
    
    # Component 4: energy
    movsd (%r11,%rax), %xmm2    # rho_A
    movsd 8(%r11,%rax), %xmm3   # u_A
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4          # u_A^2
    movsd 16(%r11,%rax), %xmm3  # v_A
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5          # v_A^2
    addsd %xmm5, %xmm4
    movsd 24(%r11,%rax), %xmm3  # w_A
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5          # w_A^2
    addsd %xmm5, %xmm4
    divsd .LC_two(%rip), %xmm4  # (u_A^2+v_A^2+w_A^2)/2
    mulsd %xmm2, %xmm4          # rho_A*(u_A^2+v_A^2+w_A^2)/2
    movsd 48(%r11,%rax), %xmm2  # e_A
    addsd %xmm2, %xmm4
    
    movsd (%r11,%rcx), %xmm2    # rho_B
    movsd 8(%r11,%rcx), %xmm3   # u_B
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5          # u_B^2
    movsd 16(%r11,%rcx), %xmm3  # v_B
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6          # v_B^2
    addsd %xmm6, %xmm5
    movsd 24(%r11,%rcx), %xmm3  # w_B
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6          # w_B^2
    addsd %xmm6, %xmm5
    divsd .LC_two(%rip), %xmm5  # (u_B^2+v_B^2+w_B^2)/2
    mulsd %xmm2, %xmm5          # rho_B*(u_B^2+v_B^2+w_B^2)/2
    movsd 48(%r11,%rcx), %xmm2  # e_B
    addsd %xmm2, %xmm5
    
    subsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd 32(%r8), %xmm2
    addsd %xmm4, %xmm2
    movsd %xmm2, 32(%r8)
    
    jmp .Lnext_face
    
.Lzero_flux_at_face:
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)
    
.Lnext_face:
    incq %r9
    jmp .Lface_loop
    
.Lfaces_done:
    # Clean up allocated memory
    movq %r10, %rax
    addq $2, %rax
    shlq $3, %rax
    addq %rax, %rsp
    
    # Restore registers and return
    addq $320, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.LC_one:
    .double 1.0

.LC_two:
    .double 2.0
