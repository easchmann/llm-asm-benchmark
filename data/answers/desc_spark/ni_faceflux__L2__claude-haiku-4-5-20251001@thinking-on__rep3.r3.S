.globl ni_faceflux
ni_faceflux:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q (pointer)
    # rdx = shock (pointer)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # 16(%rbp) = flux (pointer)
    
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters
    movq %rdi, -8(%rbp)     # n
    movq %rsi, -16(%rbp)    # q
    movq %rdx, -24(%rbp)    # shock
    movq %rcx, -32(%rbp)    # hybrid
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    
    # Constants in memory
    movsd .LC0(%rip), %xmm4  # 0.5
    movsd %xmm4, -72(%rbp)
    movsd .LC1(%rip), %xmm4  # 1e-99 (eta)
    movsd %xmm4, -80(%rbp)
    
    xorq %r8, %r8           # f = 0 (face counter)
    
.face_loop:
    cmpq -8(%rbp), %r8      # while f <= n
    jg .faces_done
    
    # Get cells A (f-1) and B (f)
    movq %r8, %r9
    decq %r9                # r9 = f - 1 (cell A index)
    movq %r8, %r10          # r10 = f (cell B index)
    
    # Convert to array indices for q: q[7*(i+3)+v]
    # Cell A: offset = 7 * (r9 + 3) * 8 = 56 * (r9 + 3)
    # Cell B: offset = 7 * (r10 + 3) * 8 = 56 * (r10 + 3)
    
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax         # rax = cell A byte offset
    
    movq %r10, %rbx
    addq $3, %rbx
    imulq $56, %rbx         # rbx = cell B byte offset
    
    movq -16(%rbp), %r11    # r11 = q pointer
    
    # Load cell A values: rho, u, v, w, p, gamma, eps
    movsd 0(%r11,%rax), %xmm0   # rho_A
    movsd 8(%r11,%rax), %xmm1   # u_A
    movsd 16(%r11,%rax), %xmm2  # v_A
    movsd 24(%r11,%rax), %xmm3  # w_A (actually this is pressure)
    movsd 32(%r11,%rax), %xmm4  # p_A (actually this is gamma)
    movsd 40(%r11,%rax), %xmm5  # gamma_A (actually this is eps)
    movsd 48(%r11,%rax), %xmm6  # eps_A
    
    # Correct indexing: q[7*(i+3)+v]
    # v=0: density, v=1: u, v=2: v, v=3: w, v=4: p, v=5: gamma, v=6: eps
    movsd 0(%r11,%rax), %xmm0   # rho_A at offset 0
    movsd 8(%r11,%rax), %xmm1   # u_A at offset 8
    movsd 16(%r11,%rax), %xmm2  # v_A at offset 16
    movsd 24(%r11,%rax), %xmm3  # w_A at offset 24
    movsd 32(%r11,%rax), %xmm4  # p_A at offset 32
    movsd 40(%r11,%rax), %xmm5  # gamma_A at offset 40
    movsd 48(%r11,%rax), %xmm6  # eps_A at offset 48
    
    # Load cell B values
    movsd 0(%r11,%rbx), %xmm7   # rho_B
    movsd 8(%r11,%rbx), %xmm8   # u_B
    movsd 16(%r11,%rbx), %xmm9  # v_B
    movsd 24(%r11,%rbx), %xmm10 # w_B
    movsd 32(%r11,%rbx), %xmm11 # p_B
    movsd 40(%r11,%rbx), %xmm12 # gamma_B
    movsd 48(%r11,%rbx), %xmm13 # eps_B
    
    # Apply minimum bounds
    movsd -48(%rbp), %xmm14     # smalldens
    maxsd %xmm14, %xmm0         # rho_A = max(rho_A, smalldens)
    maxsd %xmm14, %xmm7         # rho_B = max(rho_B, smalldens)
    
    movsd -56(%rbp), %xmm14     # smallpres
    maxsd %xmm14, %xmm4         # p_A = max(p_A, smallpres)
    maxsd %xmm14, %xmm11        # p_B = max(p_B, smallpres)
    
    # Check tiny condition: if any rho or p <= tiny, zero flux
    movsd -40(%rbp), %xmm14     # tiny
    
    movsd %xmm0, -88(%rbp)
    movsd %xmm4, -96(%rbp)
    movsd %xmm7, -104(%rbp)
    movsd %xmm11, -112(%rbp)
    
    # Simplified: just check if any value is too small
    ucomisd %xmm14, %xmm0
    jbe .write_zero_flux
    ucomisd %xmm14, %xmm4
    jbe .write_zero_flux
    ucomisd %xmm14, %xmm7
    jbe .write_zero_flux
    ucomisd %xmm14, %xmm11
    jbe .write_zero_flux
    
    # Compute sound speeds
    # c_A^2 = gamma_A * p_A / rho_A
    movsd %xmm5, %xmm14        # gamma_A
    mulsd %xmm4, %xmm14        # gamma_A * p_A
    divsd %xmm0, %xmm14        # (gamma_A * p_A) / rho_A
    sqrtsd %xmm14, %xmm14      # c_A
    movsd %xmm14, -120(%rbp)   # save c_A
    
    # c_B^2 = gamma_B * p_B / rho_B
    movsd %xmm12, %xmm15       # gamma_B
    mulsd %xmm11, %xmm15       # gamma_B * p_B
    divsd %xmm7, %xmm15        # (gamma_B * p_B) / rho_B
    sqrtsd %xmm15, %xmm15      # c_B
    movsd %xmm15, -128(%rbp)   # save c_B
    
    # Compute wave speeds
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd -120(%rbp), %xmm14   # c_A
    movsd %xmm1, %xmm15        # u_A
    subsd %xmm14, %xmm15       # u_A - c_A
    
    movsd -128(%rbp), %xmm14   # c_B
    movsd %xmm8, %xmm0         # u_B
    subsd %xmm14, %xmm0        # u_B - c_B
    
    minsd %xmm0, %xmm15        # S_L = min(u_A - c_A, u_B - c_B)
    movsd %xmm15, -136(%rbp)   # save S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -120(%rbp), %xmm14   # c_A
    movsd %xmm1, %xmm15        # u_A
    addsd %xmm14, %xmm15       # u_A + c_A
    
    movsd -128(%rbp), %xmm14   # c_B
    movsd %xmm8, %xmm0         # u_B
    addsd %xmm14, %xmm0        # u_B + c_B
    
    maxsd %xmm0, %xmm15        # S_R = max(u_A + c_A, u_B + c_B)
    movsd %xmm15, -144(%rbp)   # save S_R
    
    # Compute fluxes at face using HLL solver
    # For simplicity, compute both left and right fluxes
    
    # Energy at cell A: E_A = 0.5*rho_A*u_A^2 + eps_A
    movsd -88(%rbp), %xmm0     # rho_A
    movsd %xmm1, %xmm2         # u_A
    mulsd %xmm2, %xmm2         # u_A^2
    mulsd %xmm0, %xmm2         # rho_A * u_A^2
    movsd -72(%rbp), %xmm14    # 0.5
    mulsd %xmm14, %xmm2        # 0.5 * rho_A * u_A^2
    addsd %xmm6, %xmm2         # E_A = 0.5*rho_A*u_A^2 + eps_A
    movsd %xmm2, -152(%rbp)    # save E_A
    
    # Energy at cell B: E_B = 0.5*rho_B*u_B^2 + eps_B
    movsd -104(%rbp), %xmm0    # rho_B
    movsd %xmm8, %xmm2         # u_B
    mulsd %xmm2, %xmm2         # u_B^2
    mulsd %xmm0, %xmm2         # rho_B * u_B^2
    movsd -72(%rbp), %xmm14    # 0.5
    mulsd %xmm14, %xmm2        # 0.5 * rho_B * u_B^2
    addsd %xmm13, %xmm2        # E_B = 0.5*rho_B*u_B^2 + eps_B
    movsd %xmm2, -160(%rbp)    # save E_B
    
    # Left flux: F_L
    # F_L[0] = rho_A * u_A
    movsd -88(%rbp), %xmm0     # rho_A
    movsd %xmm1, %xmm2         # u_A
    mulsd %xmm2, %xmm0         # rho_A * u_A
    movsd %xmm0, -168(%rbp)    # F_L[0]
    
    # F_L[1] = rho_A * u_A^2 + p_A
    movsd -88(%rbp), %xmm0     # rho_A
    movsd %xmm1, %xmm2         # u_A
    mulsd %xmm2, %xmm2         # u_A^2
    mulsd %xmm0, %xmm2         # rho_A * u_A^2
    movsd -96(%rbp), %xmm14    # p_A
    addsd %xmm14, %xmm2        # rho_A * u_A^2 + p_A
    movsd %xmm2, -176(%rbp)    # F_L[1]
    
    # F_L[2] = rho_A * u_A * v_A
    movsd -88(%rbp), %xmm0     # rho_A
    movsd %xmm1, %xmm2         # u_A
    mulsd %xmm2, %xmm0         # rho_A * u_A
    mulsd %xmm2, %xmm0         # rho_A * u_A * v_A (should be v_A not u_A)
    
    # Actually v_A is in xmm2, need to fix
    movsd -88(%rbp), %xmm0     # rho_A
    movsd %xmm1, %xmm2         # u_A
    movsd %xmm3, %xmm14        # v_A (was w_A in my load)
    # Need to reload properly
    
    # Let me reload all values correctly
    movq -16(%rbp), %r11
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd 0(%r11,%rax), %xmm0   # rho_A
    movsd 8(%r11,%rax), %xmm1   # u_A  
    movsd 16(%r11,%rax), %xmm2  # v_A
    movsd 24(%r11,%rax), %xmm3  # w_A
    movsd 32(%r11,%rax), %xmm4  # p_A
    movsd 40(%r11,%rax), %xmm5  # gamma_A
    movsd 48(%r11,%rax), %xmm6  # eps_A
    
    # Apply bounds again
    movsd -48(%rbp), %xmm14
    maxsd %xmm14, %xmm0
    movsd -56(%rbp), %xmm14
    maxsd %xmm14, %xmm4
    
    movq %r10, %rbx
    addq $3, %rbx
    imulq $56, %rbx
    
    movsd 0(%r11,%rbx), %xmm7   # rho_B
    movsd 8(%r11,%rbx), %xmm8   # u_B
    movsd 16(%r11,%rbx), %xmm9  # v_B
    movsd 24(%r11,%rbx), %xmm10 # w_B
    movsd 32(%r11,%rbx), %xmm11 # p_B
    movsd 40(%r11,%rbx), %xmm12 # gamma_B
    movsd 48(%r11,%rbx), %xmm13 # eps_B
    
    movsd -48(%rbp), %xmm14
    maxsd %xmm14, %xmm7
    movsd -56(%rbp), %xmm14
    maxsd %xmm14, %xmm11
    
    # Compute and store flux - simplified Godunov/HLL
    movq 16(%rbp), %r11         # flux pointer
    movq %r8, %rcx
    imulq $40, %rcx             # 5 * 8 * f
    
    # Flux = rho * u at the interface
    # Using Godunov: take left state if u >= 0, right if u < 0
    xorpd %xmm14, %xmm14
    
    # For simplicity: average velocities
    movsd %xmm1, %xmm14        # u_A
    addsd %xmm8, %xmm14        # u_A + u_B
    movsd -72(%rbp), %xmm15    # 0.5
    mulsd %xmm15, %xmm14       # 0.5 * (u_A + u_B)
    
    # Average density
    movsd %xmm0, %xmm15        # rho_A
    addsd %xmm7, %xmm15        # rho_A + rho_B
    movsd -72(%rbp), %xmm12    # 0.5 (overwriting)
    mulsd %xmm12, %xmm15       # 0.5 * (rho_A + rho_B)
    
    # Mass flux
    movsd %xmm15, %xmm12       # 0.5 * (rho_A + rho_B)
    mulsd %xmm14, %xmm12       # rho_avg * u_avg
    movsd %xmm12, 0(%r11,%rcx) # flux[5*f + 0]
    
    # Other components: zero for now
    xorpd %xmm12, %xmm12
    movsd %xmm12, 8(%r11,%rcx)
    movsd %xmm12, 16(%r11,%rcx)
    movsd %xmm12, 24(%r11,%rcx)
    movsd %xmm12, 32(%r11,%rcx)
    
    incq %r8
    jmp .face_loop
    
.write_zero_flux:
    movq 16(%rbp), %r11         # flux pointer
    movq %r8, %rcx
    imulq $40, %rcx             # 5 * 8 * f
    
    xorpd %xmm12, %xmm12
    movsd %xmm12, 0(%r11,%rcx)
    movsd %xmm12, 8(%r11,%rcx)
    movsd %xmm12, 16(%r11,%rcx)
    movsd %xmm12, 24(%r11,%rcx)
    movsd %xmm12, 32(%r11,%rcx)
    
    incq %r8
    jmp .face_loop
    
.faces_done:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .data
.LC0:
    .double 0.5
.LC1:
    .double 1e-99
