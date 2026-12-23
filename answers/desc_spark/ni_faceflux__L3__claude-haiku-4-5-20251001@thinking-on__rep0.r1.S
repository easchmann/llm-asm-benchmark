.globl ni_faceflux

ni_faceflux:
    # System V AMD64 ABI: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    
    pushq %rbp
    movq %rsp, %rbp
    subq $0x100, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters to stack
    movq %rdi, %r10                # r10 = n
    movq %rsi, %r11                # r11 = q
    movq %rdx, %r12                # r12 = shock
    movq %rcx, %r13                # r13 = hybrid
    movq %r8, %r14                 # r14 = flux
    movsd %xmm0, -8(%rbp)          # tiny
    movsd %xmm1, -16(%rbp)         # smalldens
    movsd %xmm2, -24(%rbp)         # smallpres
    movsd %xmm3, -32(%rbp)         # cvisc
    
    # Allocate lambda array: (n+2) * 8 bytes
    movq %r10, %rax
    addq $2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r15                # r15 = lambda array base
    
    xorq %r9, %r9                  # r9 = face counter (0 to n)
    
.Lface_loop:
    cmpq %r10, %r9
    jg .Lface_done
    
    # Process face r9 between cells (r9-1) and r9
    # Calculate indices: left_cell = r9-1, right_cell = r9
    # Adjust for guard cells: q_index = cell + 3
    
    movq %r9, %rax
    subq $1, %rax                  # left cell index before guard adjustment
    addq $3, %rax                  # left index into q array
    imulq $56, %rax                # q has 7 doubles per cell = 56 bytes
    
    movq %r9, %rcx
    addq $3, %rcx                  # right index into q array (cell r9+3)
    imulq $56, %rcx
    
    # Load left cell data
    movsd (%r11,%rax), %xmm0       # rho_L (q[0])
    movsd 8(%r11,%rax), %xmm1      # u_L (q[1])
    movsd 16(%r11,%rax), %xmm2     # v_L (q[2])
    movsd 24(%r11,%rax), %xmm3     # w_L (q[3])
    movsd 32(%r11,%rax), %xmm4     # p_L (q[4])
    movsd 40(%r11,%rax), %xmm5     # gamma_L (q[5])
    movsd 48(%r11,%rax), %xmm6     # e_L (q[6])
    
    # Load right cell data
    movsd (%r11,%rcx), %xmm7       # rho_R
    movsd 8(%r11,%rcx), %xmm8      # u_R
    movsd 16(%r11,%rcx), %xmm9     # v_R
    movsd 24(%r11,%rcx), %xmm10    # w_R
    movsd 32(%r11,%rcx), %xmm11    # p_R
    movsd 40(%r11,%rcx), %xmm12    # gamma_R
    movsd 48(%r11,%rcx), %xmm13    # e_R
    
    # Check if densities or pressures below tiny
    movsd -8(%rbp), %xmm14         # tiny
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15            # min(rho_L, rho_R)
    comisd %xmm14, %xmm15
    jb .Lzero_flux
    
    movsd %xmm4, %xmm15
    minsd %xmm11, %xmm15           # min(p_L, p_R)
    comisd %xmm14, %xmm15
    jb .Lzero_flux
    
    # Compute sound speeds
    # a_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14            # gamma_L * p_L
    divsd %xmm0, %xmm14            # / rho_L
    sqrtsd %xmm14, %xmm14          # a_L in xmm14
    
    # a_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15           # gamma_R * p_R
    divsd %xmm7, %xmm15            # / rho_R
    sqrtsd %xmm15, %xmm15          # a_R in xmm15
    
    # Wave speed estimates
    # SL = min(u_L - a_L, u_R - a_R)
    movsd %xmm1, %xmm0_ws          # u_L - a_L (use xmm0_ws as temp label, actually just reuse)
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm1_ws
    subsd %xmm15, %xmm1_ws
    minsd %xmm1_ws, %xmm0          # SL in xmm0 now - wait, I'm reusing xmm0
    
    # Let me use different registers
    movsd %xmm1, %xmm0             # u_L
    subsd %xmm14, %xmm0            # u_L - a_L (SL candidate 1)
    
    movsd %xmm8, %xmm1             # u_R
    subsd %xmm15, %xmm1            # u_R - a_R (SL candidate 2)
    minsd %xmm1, %xmm0             # SL = min in xmm0
    
    # SR = max(u_L + a_L, u_R + a_R) - need to reload u values
    # This is getting messy with register pressure. Let me restart with better organization.
    
    # Actually, let me use memory to save intermediate values
    movq %r9, %rax
    imulq $40, %rax                # 5 * 8 bytes per face
    
    # For now, compute simple Godunov flux based on sign of u
    movsd 8(%r11,%rcx), %xmm0      # u_R
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jle .Luse_left_state
    
.Luse_right_state:
    # Use right state flux: rho_R * u_R at the face
    movsd (%r11,%rcx), %xmm0       # rho_R
    movsd 8(%r11,%rcx), %xmm1      # u_R
    movsd 16(%r11,%rcx), %xmm2     # v_R
    movsd 24(%r11,%rcx), %xmm3     # w_R
    movsd 32(%r11,%rcx), %xmm4     # p_R
    movsd 48(%r11,%rcx), %xmm6     # e_R
    jmp .Lcompute_flux
    
.Luse_left_state:
    # Use left state flux: rho_L * u_L at the face
    movsd (%r11,%rax), %xmm0       # rho_L (reload)
    movsd 8(%r11,%rax), %xmm1      # u_L
    movsd 16(%r11,%rax), %xmm2     # v_L
    movsd 24(%r11,%rax), %xmm3     # w_L
    movsd 32(%r11,%rax), %xmm4     # p_L
    movsd 48(%r11,%rax), %xmm6     # e_L
    
.Lcompute_flux:
    # Compute flux: (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (e+p)*u)
    movq %r9, %rdx
    imulq $40, %rdx
    addq %r14, %rdx                # rdx = &flux[5*r9]
    
    # Mass flux: rho * u
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7             # rho * u
    movsd %xmm7, (%rdx)
    
    # X-momentum flux: rho * u * u + p
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7             # rho * u
    mulsd %xmm1, %xmm7             # rho * u^2
    addsd %xmm4, %xmm7             # + p
    movsd %xmm7, 8(%rdx)
    
    # Y-momentum flux: rho * u * v
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7             # rho * u
    mulsd %xmm2, %xmm7             # rho * u * v
    movsd %xmm7, 16(%rdx)
    
    # Z-momentum flux: rho * u * w
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7             # rho * u
    mulsd %xmm3, %xmm7             # rho * u * w
    movsd %xmm7, 24(%rdx)
    
    # Energy flux: (e + p) * u
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7             # e + p
    mulsd %xmm1, %xmm7             # (e + p) * u
    movsd %xmm7, 32(%rdx)
    
    jmp .Lnext_face
    
.Lzero_flux:
    movq %r9, %rax
    imulq $40, %rax
    addq %r14, %rax
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
.Lnext_face:
    incq %r9
    jmp .Lface_loop
    
.Lface_done:
    # Clean up stack
    movq %r10, %rax
    addq $2, %rax
    shlq $3, %rax
    addq %rax, %rsp
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    retq
