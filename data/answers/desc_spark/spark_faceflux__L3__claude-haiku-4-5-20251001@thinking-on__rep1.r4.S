.section .rodata
.align 8
const_zero:      .double 0.0
const_one:       .double 1.0
const_two:       .double 2.0
const_half:      .double 0.5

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
    
    # Save parameters in registers
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q (primitive state)
    mov %rdx, %r14              # shock
    mov %ecx, %r15d             # hybrid (32-bit int)
    mov %r8, %rbx               # flux (output)
    
    # Store FP parameters on stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Loop over faces
    xor %r10d, %r10d            # face index f
    
.face_loop:
    cmp %r12d, %r10d
    jg .face_done
    
    # Left cell index is f-1 (accounting for offset)
    mov %r10, %rax
    sub $1, %rax                # f - 1
    add $4, %rax                # offset for cells -4..n+3
    imul $56, %rax              # 7 doubles * 8 bytes
    
    # Load left cell state
    movsd 0(%r13,%rax), %xmm4   # rhoL
    movsd 8(%r13,%rax), %xmm5   # uL
    movsd 16(%r13,%rax), %xmm6  # vL
    movsd 24(%r13,%rax), %xmm7  # wL
    movsd 32(%r13,%rax), %xmm8  # pL
    movsd 40(%r13,%rax), %xmm9  # gammaL
    movsd 48(%r13,%rax), %xmm10 # eL
    
    # Right cell index is f
    mov %r10, %rax
    add $4, %rax                # offset
    imul $56, %rax              # 7 doubles * 8 bytes
    
    # Load right cell state
    movsd 0(%r13,%rax), %xmm11  # rhoR
    movsd 8(%r13,%rax), %xmm12  # uR
    movsd 16(%r13,%rax), %xmm13 # vR
    movsd 24(%r13,%rax), %xmm0  # wR (temp)
    movsd 32(%r13,%rax), %xmm1  # pR (temp)
    movsd 40(%r13,%rax), %xmm2  # gammaR (temp)
    movsd 48(%r13,%rax), %xmm3  # eR (temp)
    
    # Save right cell values
    movsd %xmm0, -40(%rbp)      # wR
    movsd %xmm1, -48(%rbp)      # pR
    movsd %xmm2, -56(%rbp)      # gammaR
    movsd %xmm3, -64(%rbp)      # eR
    
    # Check if tiny condition applies (step 3)
    movsd -8(%rbp), %xmm0       # tiny
    movsd const_zero(%rip), %xmm1
    
    # Check densities > tiny
    ucomisd %xmm1, %xmm4        # rhoL > 0?
    jbe .zero_flux
    ucomisd %xmm0, %xmm4        # rhoL < tiny?
    jb .zero_flux
    
    ucomisd %xmm1, %xmm11       # rhoR > 0?
    jbe .zero_flux
    ucomisd %xmm0, %xmm11       # rhoR < tiny?
    jb .zero_flux
    
    # Check pressures > tiny
    ucomisd %xmm1, %xmm8        # pL > 0?
    jbe .zero_flux
    ucomisd %xmm0, %xmm8        # pL < tiny?
    jb .zero_flux
    
    movsd -48(%rbp), %xmm0      # pR
    ucomisd %xmm1, %xmm0        # pR > 0?
    jbe .zero_flux
    movsd -8(%rbp), %xmm1       # tiny
    ucomisd %xmm1, %xmm0        # pR < tiny?
    jb .zero_flux
    
    # Compute sound speeds
    movsd %xmm9, %xmm0          # gammaL
    mulsd %xmm8, %xmm0          # gammaL * pL
    divsd %xmm4, %xmm0          # / rhoL
    sqrtsd %xmm0, %xmm0         # aL
    movsd %xmm0, -72(%rbp)      # save aL
    
    movsd -56(%rbp), %xmm0      # gammaR
    mulsd -48(%rbp), %xmm0      # gammaR * pR
    divsd %xmm11, %xmm0         # / rhoR
    sqrtsd %xmm0, %xmm0         # aR
    movsd %xmm0, -80(%rbp)      # save aR
    
    # Compute SL = min(uL - aL, uR - aR)
    movsd %xmm5, %xmm0          # uL
    subsd -72(%rbp), %xmm0      # uL - aL
    movsd %xmm12, %xmm1         # uR
    subsd -80(%rbp), %xmm1      # uR - aR
    comisd %xmm1, %xmm0
    jbe .sl_is_left
    movsd %xmm1, %xmm0
.sl_is_left:
    movsd %xmm0, -88(%rbp)      # SL
    
    # Compute SR = max(uL + aL, uR + aR)
    movsd %xmm5, %xmm0          # uL
    addsd -72(%rbp), %xmm0      # uL + aL
    movsd %xmm12, %xmm1         # uR
    addsd -80(%rbp), %xmm1      # uR + aR
    comisd %xmm1, %xmm0
    jae .sr_is_right
    movsd %xmm1, %xmm0
.sr_is_right:
    movsd %xmm0, -96(%rbp)      # SR
    
    # Compute total energies: E = 0.5 * rho * (u^2 + v^2 + w^2) + e
    # Left energy
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0          # uL^2
    movsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1          # vL^2
    addsd %xmm1, %xmm0          # uL^2 + vL^2
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1          # wL^2
    addsd %xmm1, %xmm0          # uL^2 + vL^2 + wL^2
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0          # 0.5 * (u^2 + v^2 + w^2)
    mulsd %xmm4, %xmm0          # rho * 0.5 * (u^2 + v^2 + w^2)
    addsd %xmm10, %xmm0         # + eL
    movsd %xmm0, -104(%rbp)     # EL
    
    # Right energy
    movsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0          # uR^2
    movsd %xmm13, %xmm1
    mulsd %xmm1, %xmm1          # vR^2
    addsd %xmm1, %xmm0          # uR^2 + vR^2
    movsd -40(%rbp), %xmm1      # wR
    mulsd %xmm1, %xmm1          # wR^2
    addsd %xmm1, %xmm0          # uR^2 + vR^2 + wR^2
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0         # rho * 0.5 * (u^2 + v^2 + w^2)
    movsd -64(%rbp), %xmm1      # eR
    addsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)     # ER
    
    # Use left physical flux as simplified Riemann solution
    mov %r10, %rax
    imul $5, %rax
    
    # flux[0] = rho * u
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    
    # flux[1] = rho * u * u + p
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0          # u^2
    mulsd %xmm4, %xmm0          # rho * u^2
    addsd %xmm8, %xmm0          # + p
    movsd %xmm0, 8(%rbx,%rax,8)
    
    # flux[2] = rho * u * v
    movsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0          # u * v
    mulsd %xmm4, %xmm0          # rho * u * v
    movsd %xmm0, 16(%rbx,%rax,8)
    
    # flux[3] = rho * u * w
    movsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0          # u * w
    mulsd %xmm4, %xmm0          # rho * u * w
    movsd %xmm0, 24(%rbx,%rax,8)
    
    # flux[4] = (E + p) * u
    movsd -104(%rbp), %xmm0     # E
    addsd %xmm8, %xmm0          # E + p
    mulsd %xmm5, %xmm0          # * u
    movsd %xmm0, 32(%rbx,%rax,8)
    
    jmp .add_visc
    
.zero_flux:
    mov %r10, %rax
    imul $5, %rax
    movsd const_zero(%rip), %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    movsd %xmm0, 8(%rbx,%rax,8)
    movsd %xmm0, 16(%rbx,%rax,8)
    movsd %xmm0, 24(%rbx,%rax,8)
    movsd %xmm0, 32(%rbx,%rax,8)
    
.add_visc:
    # Add artificial viscosity
    movsd -32(%rbp), %xmm0      # cvisc
    movsd const_zero(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face
    
    # nu = cvisc * max(uL - uR, 0)
    movsd %xmm5, %xmm1          # uL
    subsd %xmm12, %xmm1         # uL - uR
    movsd const_zero(%rip), %xmm2
    comisd %xmm2, %xmm1
    jge .nu_ok
    movsd %xmm2, %xmm1
.nu_ok:
    mulsd %xmm0, %xmm1          # nu
    
    # Add nu * (rho_L - rho_R)
    mov %r10, %rax
    imul $5, %rax
    movsd 0(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    subsd %xmm11, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 0(%rbx,%rax,8)
    
    # Add nu * (rho_L*u_L - rho_R*u_R)
    movsd 8(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rbx,%rax,8)
    
    # Add nu * (rho_L*v_L - rho_R*v_R)
    movsd 16(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm13, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rbx,%rax,8)
    
    # Add nu * (rho_L*w_L - rho_R*w_R)
    movsd 24(%rbx,%rax,8), %xmm0
    movsd %xmm4, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm11, %xmm3
    movsd -40(%rbp), %xmm9       # wR
    mulsd %xmm9, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rbx,%rax,8)
    
    # Add nu * (E_L - E_R)
    movsd 32(%rbx,%rax,8), %xmm0
    movsd -104(%rbp), %xmm2     # EL
    movsd -112(%rbp), %xmm3     # ER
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
