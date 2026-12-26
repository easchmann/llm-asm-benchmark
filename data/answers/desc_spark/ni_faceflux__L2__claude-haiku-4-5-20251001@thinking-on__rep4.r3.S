.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $16384, %rsp
    
    # Save arguments
    movq %rdi, %r12                # n
    movq %rsi, %r13                # q
    movq %rdx, %r14                # shock
    movl %ecx, %r15d               # hybrid
    movsd %xmm0, -8(%rbp)          # tiny
    movsd %xmm1, -16(%rbp)         # smalldens
    movsd %xmm2, -24(%rbp)         # smallpres
    movsd %xmm3, -32(%rbp)         # cvisc
    movq 16(%rbp), %rbx            # flux
    
    # r10 = face index
    xorq %r10, %r10
    
.face_loop:
    cmpq %r12, %r10
    jg .done
    
    # Get cell indices: left = r10-1, right = r10
    movq %r10, %r9
    subq $1, %r9                   # r9 = left cell
    movq %r10, %r11                # r11 = right cell
    
    # Load left cell state
    movq %r9, %rax
    addq $3, %rax                  # shift by 3 for guard cells
    imulq $56, %rax                # 7*8 bytes per cell
    
    movsd (%r13,%rax), %xmm4       # rho_L
    movsd 8(%r13,%rax), %xmm5      # u_L
    movsd 16(%r13,%rax), %xmm6     # v_L
    movsd 24(%r13,%rax), %xmm7     # w_L
    movsd 32(%r13,%rax), %xmm8     # p_L
    movsd 40(%r13,%rax), %xmm9     # gamma_L
    movsd 48(%r13,%rax), %xmm10    # eps_L
    
    # Store left state in temp area
    movsd %xmm4, 256(%rsp)         # rho_L
    movsd %xmm5, 264(%rsp)         # u_L
    movsd %xmm6, 272(%rsp)         # v_L
    movsd %xmm7, 280(%rsp)         # w_L
    movsd %xmm8, 288(%rsp)         # p_L
    movsd %xmm9, 296(%rsp)         # gamma_L
    movsd %xmm10, 304(%rsp)        # eps_L
    
    # Load right cell state
    movq %r11, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    movsd 16(%r13,%rax), %xmm6
    movsd 24(%r13,%rax), %xmm7
    movsd 32(%r13,%rax), %xmm8
    movsd 40(%r13,%rax), %xmm9
    movsd 48(%r13,%rax), %xmm10
    
    # Store right state in temp area
    movsd %xmm4, 312(%rsp)         # rho_R
    movsd %xmm5, 320(%rsp)         # u_R
    movsd %xmm6, 328(%rsp)         # v_R
    movsd %xmm7, 336(%rsp)         # w_R
    movsd %xmm8, 344(%rsp)         # p_R
    movsd %xmm9, 352(%rsp)         # gamma_R
    movsd %xmm10, 360(%rsp)        # eps_R
    
    # Clamp densities and pressures
    movsd -16(%rbp), %xmm0         # smalldens
    movsd 256(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 312(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 312(%rsp)
    
    movsd -24(%rbp), %xmm0         # smallpres
    movsd 288(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 288(%rsp)
    
    movsd 344(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 344(%rsp)
    
    # Compute sound speeds and wave speeds
    movsd 288(%rsp), %xmm0         # p_L
    movsd 256(%rsp), %xmm1         # rho_L
    movsd 296(%rsp), %xmm2         # gamma_L
    
    mulsd %xmm2, %xmm0             # gamma_L * p_L
    divsd %xmm1, %xmm0             # a_L^2 = gamma*p/rho
    sqrtsd %xmm0, %xmm0            # c_L
    movsd %xmm0, 368(%rsp)         # c_L
    
    movsd 344(%rsp), %xmm0         # p_R
    movsd 312(%rsp), %xmm1         # rho_R
    movsd 352(%rsp), %xmm2         # gamma_R
    
    mulsd %xmm2, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 376(%rsp)         # c_R
    
    # Compute wave speeds
    movsd 264(%rsp), %xmm0         # u_L
    movsd 368(%rsp), %xmm1         # c_L
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2             # u_L - c_L
    
    movsd 320(%rsp), %xmm3         # u_R
    movsd 376(%rsp), %xmm4         # c_R
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5             # u_R - c_R
    
    minsd %xmm5, %xmm2             # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm2, 384(%rsp)
    
    movsd 264(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    addsd %xmm1, %xmm0             # u_L + c_L
    
    movsd 320(%rsp), %xmm2
    movsd 376(%rsp), %xmm3
    addsd %xmm3, %xmm2             # u_R + c_R
    
    maxsd %xmm2, %xmm0             # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm0, 392(%rsp)
    
    # Check for near-zero density/pressure (zero flux case)
    xorpd %xmm0, %xmm0
    movsd -8(%rbp), %xmm1          # tiny
    
    movsd 256(%rsp), %xmm2
    comisd %xmm1, %xmm2
    ja .not_zero_flux
    
    # All zeros for flux
    movq %r10, %rax
    imulq $40, %rax                # 5*8 bytes per face
    addq %rbx, %rax
    pxor %xmm2, %xmm2
    movsd %xmm2, (%rax)
    movsd %xmm2, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm2, 24(%rax)
    movsd %xmm2, 32(%rax)
    jmp .next_face
    
.not_zero_flux:
    movsd 312(%rsp), %xmm2
    comisd %xmm1, %xmm2
    ja .check_pres
    
    # Zero flux
    movq %r10, %rax
    imulq $40, %rax
    addq %rbx, %rax
    pxor %xmm2, %xmm2
    movsd %xmm2, (%rax)
    movsd %xmm2, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm2, 24(%rax)
    movsd %xmm2, 32(%rax)
    jmp .next_face
    
.check_pres:
    movsd 288(%rsp), %xmm2
    comisd %xmm1, %xmm2
    ja .check_pres_r
    
    # Zero flux
    movq %r10, %rax
    imulq $40, %rax
    addq %rbx, %rax
    pxor %xmm2, %xmm2
    movsd %xmm2, (%rax)
    movsd %xmm2, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm2, 24(%rax)
    movsd %xmm2, 32(%rax)
    jmp .next_face
    
.check_pres_r:
    movsd 344(%rsp), %xmm2
    comisd %xmm1, %xmm2
    ja .compute_flux_riemann
    
    # Zero flux
    movq %r10, %rax
    imulq $40, %rax
    addq %rbx, %rax
    pxor %xmm2, %xmm2
    movsd %xmm2, (%rax)
    movsd %xmm2, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm2, 24(%rax)
    movsd %xmm2, 32(%rax)
    jmp .next_face
    
.compute_flux_riemann:
    # Compute conservative variables
    movsd 256(%rsp), %xmm0         # rho_L
    movsd 264(%rsp), %xmm1         # u_L
    movsd 272(%rsp), %xmm2         # v_L
    movsd 280(%rsp), %xmm3         # w_L
    movsd 288(%rsp), %xmm4         # p_L
    movsd 304(%rsp), %xmm5         # eps_L
    
    # E_L = eps_L + 0.5*rho_L*u_L^2 (energy per volume)
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6             # u_L^2
    mulsd %xmm0, %xmm6             # rho_L*u_L^2
    movsd .half(%rip), %xmm7
    mulsd %xmm7, %xmm6             # 0.5*rho_L*u_L^2
    addsd %xmm5, %xmm6             # E_L
    movsd %xmm6, 400(%rsp)         # E_L
    
    # Similar for right
    movsd 312(%rsp), %xmm0         # rho_R
    movsd 320(%rsp), %xmm1         # u_R
    movsd 328(%rsp), %xmm2         # v_R
    movsd 336(%rsp), %xmm3         # w_R
    movsd 344(%rsp), %xmm4         # p_R
    movsd 360(%rsp), %xmm5         # eps_R
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm0, %xmm6
    movsd .half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 408(%rsp)         # E_R
    
    # Compute F_L and F_R
    movsd 256(%rsp), %xmm0         # rho_L
    movsd 264(%rsp), %xmm1         # u_L
    movsd 288(%rsp), %xmm2         # p_L
    movsd 400(%rsp), %xmm3         # E_L
    
    # F_L[0] = rho_L * u_L
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 416(%rsp)
    
    # F_L[1] = rho_L * u_L^2 + p_L
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, 424(%rsp)
    
    # F_L[2] = rho_L * u_L * v_L
    movsd %xmm0, %xmm4
    movsd 272(%rsp), %xmm5         # v_L
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 432(%rsp)
    
    # F_L[3] = rho_L * u_L * w_L
    movsd %xmm0, %xmm4
    movsd 280(%rsp), %xmm5         # w_L
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 440(%rsp)
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 448(%rsp)
    
    # Compute F_R similarly
    movsd 312(%rsp), %xmm0         # rho_R
    movsd 320(%rsp), %xmm1         # u_R
    movsd 344(%rsp), %xmm2         # p_R
    movsd 408(%rsp), %xmm3         # E_R
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 456(%rsp)
    
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, 464(%rsp)
    
    movsd %xmm0, %xmm4
    movsd 328(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 472(%rsp)
    
    movsd %xmm0, %xmm4
    movsd 336(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 480(%rsp)
    
    movsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 488(%rsp)
    
    # Select flux based on wave speeds
    movsd 384(%rsp), %xmm0         # S_L
    movsd 392(%rsp), %xmm1         # S_R
    xorpd %xmm2, %xmm2             # 0.0
    
    comisd %xmm2, %xmm0
    jae .use_F_L                   # if S_L >= 0, use F_L
    
    comisd %xmm1, %xmm2
    jae .use_HLL                   # if 0 >= S_R, use F_R (but S_R <= 0)
    
    # 0 < S_L and 0 > S_R doesn't happen
    comisd %xmm2, %xmm1
    jbe .use_F_R                   # if S_R <= 0, use F_R
    
    # S_L < 0 and S_R > 0: use HLL
.use_HLL:
    # F = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    movsd 384(%rsp), %xmm0         # S_L
    movsd 392(%rsp), %xmm1         # S_R
    subsd %xmm0, %xmm1             # S_R - S_L
    
    # Compute for all 5 components
    # Component 0: mass
    movsd 416(%rsp), %xmm2         # F_L[0]
    movsd 456(%rsp), %xmm3         # F_R[0]
    movsd 384(%rsp), %xmm4         # S_L
    movsd 392(%rsp), %xmm5         # S_R
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6             # S_R * F_L[0]
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7             # S_L * F_R[0]
    subsd %xmm7, %xmm6             # S_R*F_L - S_L*F_R
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7             # S_R * S_L
    movsd 256(%rsp), %xmm8         # rho_L
    movsd 312(%rsp), %xmm9         # rho_R
    subsd %xmm8, %xmm9             # rho_R - rho_L
    mulsd %xmm9, %xmm7             # S_R*S_L*(rho_R - rho_L)
    addsd %xmm7, %xmm6             # numerator
    
    movsd 384(%rsp), %xmm0         # S_L
    movsd 392(%rsp), %xmm1         # S_R
    subsd %xmm0, %xmm1             # denominator
    divsd %xmm1, %xmm6
    movsd %xmm6, 496(%rsp)         # flux[0]
    
    # Component 1: x-momentum
    movsd 424(%rsp), %xmm2
    movsd 464(%rsp), %xmm3
    movsd 384(%rsp), %xmm4
    movsd 392(%rsp), %xmm5
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    movsd 256(%rsp), %xmm8
    movsd 264(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    movsd 312(%rsp), %xmm10
    movsd 320(%rsp), %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm11, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 392(%rsp), %xmm0
    movsd 384(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm6
    movsd %xmm6, 504(%rsp)         # flux[1]
    
    # Component 2: y-momentum
    movsd 432(%rsp), %xmm2
    movsd 472(%rsp), %xmm3
    movsd 384(%rsp), %xmm4
    movsd 392(%rsp), %xmm5
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    movsd 256(%rsp), %xmm8
    movsd 272(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    movsd 312(%rsp), %xmm10
    movsd 328(%rsp), %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm11, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 392(%rsp), %xmm0
    movsd 384(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm6
    movsd %xmm6, 512(%rsp)         # flux[2]
    
    # Component 3: z-momentum
    movsd 440(%rsp), %xmm2
    movsd 480(%rsp), %xmm3
    movsd 384(%rsp), %xmm4
    movsd 392(%rsp), %xmm5
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    movsd 256(%rsp), %xmm8
    movsd 280(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    movsd 312(%rsp), %xmm10
    movsd 336(%rsp), %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm11, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 392(%rsp), %xmm0
    movsd 384(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm6
    movsd %xmm6, 520(%rsp)         # flux[3]
    
    # Component 4: energy
    movsd 448(%rsp), %xmm2
    movsd 488(%rsp), %xmm3
    movsd 384(%rsp), %xmm4
    movsd 392(%rsp), %xmm5
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    movsd 400(%rsp), %xmm8
    movsd 408(%rsp), %xmm9
    subsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 392(%rsp), %xmm0
    movsd 384(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm6
    movsd %xmm6, 528(%rsp)         # flux[4]
    
    jmp .add_viscosity
    
.use_F_L:
    movsd 416(%rsp), %xmm0
    movsd %xmm0, 496(%rsp)
    movsd 424(%rsp), %xmm0
    movsd %xmm0, 504(%rsp)
    movsd 432(%rsp), %xmm0
    movsd %xmm0, 512(%rsp)
    movsd 440(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 448(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)
    jmp .add_viscosity
    
.use_F_R:
    movsd 456(%rsp), %xmm0
    movsd %xmm0, 496(%rsp)
    movsd 464(%rsp), %xmm0
    movsd %xmm0, 504(%rsp)
    movsd 472(%rsp), %xmm0
    movsd %xmm0, 512(%rsp)
    movsd 480(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)
    movsd 488(%rsp), %xmm0
    movsd %xmm0, 528(%rsp)
    
.add_viscosity:
    # Artificial viscosity term
    movsd -32(%rbp), %xmm0         # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .store_flux_final           # if cvisc == 0, skip viscosity
    
    # Compute nu = cvisc * max(u_L - u_R, 0)
    movsd 264(%rsp), %xmm1         # u_L
    movsd 320(%rsp), %xmm2         # u_R
    subsd %xmm2, %xmm1             # u_L - u_R
    xorpd %xmm2, %xmm2             # 0.0
    maxsd %xmm2, %xmm1             # max(0, u_L - u_R) in xmm1
    mulsd %xmm0, %xmm1             # nu = cvisc * max(u_L - u_R, 0)
    
    # Now xmm1 = nu
    
    # flux[0] += nu * (rho_L - rho_R)
    movsd 256(%rsp), %xmm0         # rho_L
    movsd 312(%rsp), %xmm2         # rho_R
    subsd %xmm2, %xmm0             # rho_L - rho_R
    mulsd %xmm1, %xmm0             # nu * (rho_L - rho_R)
    movsd 496(%rsp), %xmm2         # load flux[0]
    addsd %xmm0, %xmm2             # add
    movsd %xmm2, 496(%rsp)         # store
    
    # flux[1] += nu * (rho_L*u_L - rho_R*u_R)
    movsd 256(%rsp), %xmm0         # rho_L
    movsd 264(%rsp), %xmm2         # u_L
    mulsd %xmm2, %xmm0             # rho_L * u_L
    movsd 312(%rsp), %xmm2         # rho_R
    movsd 320(%rsp), %xmm3         # u_R
    mulsd %xmm3, %xmm2             # rho_R * u_R
    subsd %xmm2, %xmm0             # rho_L*u_L - rho_R*u_R
    mulsd %xmm1, %xmm0             # nu * (rho_L*u_L - rho_R*u_R)
    movsd 504(%rsp), %xmm2         # load flux[1]
    addsd %xmm0, %xmm2             # add
    movsd %xmm2, 504(%rsp)         # store
    
    # flux[2] += nu * (rho_L*v_L - rho_R*v_R)
    movsd 256(%rsp), %xmm0         # rho_L
    movsd 272(%rsp), %xmm2         # v_L
    mulsd %xmm2, %xmm0             # rho_L * v_L
    movsd 312(%rsp), %xmm2         # rho_R
    movsd 328(%rsp), %xmm3         # v_R
    mulsd %xmm3, %xmm2             # rho_R * v_R
    subsd %xmm2, %xmm0             # rho_L*v_L - rho_R*v_R
    mulsd %xmm1, %xmm0             # nu * (rho_L*v_L - rho_R*v_R)
    movsd 512(%rsp), %xmm2         # load flux[2]
    addsd %xmm0, %xmm2             # add
    movsd %xmm2, 512(%rsp)         # store
    
    # flux[3] += nu * (rho_L*w_L - rho_R*w_R)
    movsd 256(%rsp), %xmm0         # rho_L
    movsd 280(%rsp), %xmm2         # w_L
    mulsd %xmm2, %xmm0             # rho_L * w_L
    movsd 312(%rsp), %xmm2         # rho_R
    movsd 336(%rsp), %xmm3         # w_R
    mulsd %xmm3, %xmm2             # rho_R * w_R
    subsd %xmm2, %xmm0             # rho_L*w_L - rho_R*w_R
    mulsd %xmm1, %xmm0             # nu * (rho_L*w_L - rho_R*w_R)
    movsd 520(%rsp), %xmm2         # load flux[3]
    addsd %xmm0, %xmm2             # add
    movsd %xmm2, 520(%rsp)         # store
    
    # flux[4] += nu * (E_L - E_R)
    movsd 400(%rsp), %xmm0         # E_L
    movsd 408(%rsp), %xmm2         # E_R
    subsd %xmm2, %xmm0             # E_L - E_R
    mulsd %xmm1, %xmm0             # nu * (E_L - E_R)
    movsd 528(%rsp), %xmm2         # load flux[4]
    addsd %xmm0, %xmm2             # add
    movsd %xmm2, 528(%rsp)         # store
    
.store_flux_final:
    # Store flux to output array
    movq %r10, %rax
    imulq $40, %rax                # 5*8 per face
    addq %rbx, %rax
    
    movsd 496(%rsp), %xmm0
    movsd %xmm0, (%rax)
    movsd 504(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 512(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 520(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 528(%rsp), %xmm0
    movsd %xmm0, 32(%rax)
    
.next_face:
    incq %r10
    jmp .face_loop
    
.done:
    addq $16384, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.half: .double 0.5
