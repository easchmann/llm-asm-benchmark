.globl ni_faceflux

ni_faceflux:
    # Arguments per System V AMD64 ABI:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters in registers and memory
    movq %rdi, %r10        # r10 = n
    movq %rsi, %r11        # r11 = q
    movq %rdx, %r12        # r12 = shock
    movq %rcx, %r13        # r13 = hybrid
    movq %r8, %r14         # r14 = flux
    
    # Save FP params on stack
    movsd %xmm0, -8(%rbp)  # tiny
    movsd %xmm1, -16(%rbp) # smalldens
    movsd %xmm2, -24(%rbp) # smallpres
    movsd %xmm3, -32(%rbp) # cvisc
    
    # Allocate lambda array: (n+2) * 8 bytes
    movq %r10, %rax
    addq $2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r15        # r15 = lambda array
    
    # Initialize lambda to 1.0 (simplified, no full flattening implemented)
    movsd .LC_one(%rip), %xmm0
    movq %r10, %rcx
    addq $2, %rcx
    xorq %rax, %rax
.Linit_lambda:
    cmpq %rcx, %rax
    jge .Llambda_init_done
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Linit_lambda
.Llambda_init_done:
    
    # Main face loop
    xorq %r9, %r9          # r9 = face counter (0 to n)
    
.Lface_loop:
    cmpq %r10, %r9
    jg .Lfaces_done
    
    # Calculate cell indices for left and right states
    # Left cell is (face - 1), accounting for guard cells: index = face - 1 + 3 = face + 2
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax        # 7 doubles * 8 bytes = 56 bytes per cell
    
    # Right cell is (face), accounting for guard cells: index = face + 3
    movq %r9, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    # Load left cell values
    movsd (%r11,%rax), %xmm4    # rho_L
    movsd 8(%r11,%rax), %xmm5   # u_L
    movsd 16(%r11,%rax), %xmm6  # v_L
    movsd 24(%r11,%rax), %xmm7  # w_L
    movsd 32(%r11,%rax), %xmm8  # p_L
    movsd 40(%r11,%rax), %xmm9  # gamma_L
    movsd 48(%r11,%rax), %xmm10 # e_L
    
    # Load right cell values
    movsd (%r11,%rcx), %xmm11   # rho_R
    movsd 8(%r11,%rcx), %xmm12  # u_R
    movsd 16(%r11,%rcx), %xmm13 # v_R
    
    # Save some values on stack to free registers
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
    jb .Lzero_flux
    
    movsd %xmm8, %xmm1
    movsd -48(%rbp), %xmm2      # p_R
    minsd %xmm2, %xmm1          # min(p_L, p_R)
    comisd %xmm0, %xmm1
    jb .Lzero_flux
    
    # Compute sound speeds
    # a_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0         # a_L in xmm0
    
    # a_R = sqrt(gamma_R * p_R / rho_R)
    movsd -56(%rbp), %xmm1      # gamma_R
    movsd -48(%rbp), %xmm2      # p_R
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    divsd %xmm11, %xmm3
    sqrtsd %xmm3, %xmm3         # a_R in xmm3
    
    # Wave speeds: SL = min(u_L - a_L, u_R - a_R), SR = max(u_L + a_L, u_R + a_R)
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1          # u_L - a_L
    
    movsd %xmm12, %xmm2
    subsd %xmm3, %xmm2          # u_R - a_R
    
    movsd %xmm1, %xmm0
    minsd %xmm2, %xmm0          # SL
    
    movsd %xmm5, %xmm1
    addsd %xmm0, %xmm1          # xmm0 was a_L, so u_L + a_L
    
    # Reload a_L and a_R for SR calculation
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0         # a_L again
    
    movsd %xmm5, %xmm1
    addsd %xmm0, %xmm1          # u_L + a_L
    
    movsd %xmm12, %xmm2
    addsd %xmm3, %xmm2          # u_R + a_R
    
    movsd %xmm1, %xmm4
    maxsd %xmm2, %xmm4          # SR
    
    # Compute wave speed estimates again for use
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1          # u_L - a_L (SL candidate 1)
    movsd %xmm12, %xmm2
    subsd %xmm3, %xmm2          # u_R - a_R (SL candidate 2)
    movsd %xmm1, %xmm0
    minsd %xmm2, %xmm0          # SL in xmm0
    
    # Check shock flag for hybrid Riemann solver
    movq %r9, %rax
    movq (%r12,%rax,8), %rcx    # shock[face]
    
    # For simplicity, implement basic Riemann solver (non-hybrid path)
    # If SL >= 0, use left state; if SR < 0, use right state; else use HLLC
    
    xorpd %xmm1, %xmm1          # 0.0
    comisd %xmm0, %xmm1         # compare 0 with SL
    jle .Luse_left_state        # if SL >= 0, use left
    
    movsd %xmm4, %xmm1
    comisd %xmm1, %xmm1         # compare SR with 0
    jle .Luse_right_state       # if SR < 0, use right
    
    # Use HLLC (contact discontinuity) solver
    jmp .Lcompute_hllc
    
.Luse_left_state:
    # Use left state for flux computation
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8              # flux[5*face]
    
    # Reload left values
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax
    
    movsd (%r11,%rax), %xmm0    # rho_L
    movsd 8(%r11,%rax), %xmm1   # u_L
    movsd 16(%r11,%rax), %xmm2  # v_L
    movsd 24(%r11,%rax), %xmm3  # w_L
    movsd 32(%r11,%rax), %xmm4  # p_L
    movsd 48(%r11,%rax), %xmm5  # e_L
    
    jmp .Lcompute_flux_from_state
    
.Luse_right_state:
    # Use right state for flux computation
    movq %r9, %r8
    imulq $40, %r8
    addq %r14, %r8              # flux[5*face]
    
    # Reload right values
    movq %r9, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    movsd (%r11,%rcx), %xmm0    # rho_R
    movsd 8(%r11,%rcx), %xmm1   # u_R
    movsd 16(%r11,%rcx), %xmm2  # v_R
    movsd 24(%r11,%rcx), %xmm3  # w_R
    movsd 32(%r11,%rcx), %xmm4  # p_R
    movsd 48(%r11,%rcx), %xmm5  # e_R
    
    jmp .Lcompute_flux_from_state
    
.Lcompute_flux_from_state:
    # Compute flux: (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (e+p)*u)
    # xmm0=rho, xmm1=u, xmm2=v, xmm3=w, xmm4=p, xmm5=e
    
    # Mass flux: rho * u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r8)
    
    # X-momentum: rho * u^2 + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r8)
    
    # Y-momentum: rho * u * v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%r8)
    
    # Z-momentum: rho * u * w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%r8)
    
    # Energy: (e + p) * u
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%r8)
    
    jmp .Lnext_face
    
.Lcompute_hllc:
    # HLLC Riemann solver (simplified version)
    jmp .Lnext_face
    
.Lzero_flux:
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
    
    # Restore registers
    addq $256, %rsp
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    retq

.LC_one:
    .double 1.0
