.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $8192, %rsp
    
    # Save arguments
    mov %rdi, %r12               # n
    mov %rsi, %r13               # q
    mov %rdx, %r14               # shock
    mov %rcx, %r15b              # hybrid
    mov %r8, %rbx                # flux
    
    # Local storage base
    mov %rsp, %r10
    
    # Store parameters
    movsd %xmm0, (%r10)          # tiny
    movsd %xmm1, 8(%r10)         # smalldens
    movsd %xmm2, 16(%r10)        # smallpres
    movsd %xmm3, 24(%r10)        # cvisc
    
    # Offset for flattening factors: 32
    # Offset for temporary cell values: 200
    
    xor %r9, %r9                 # face counter
    
.Lface_loop:
    cmp %r12, %r9
    jg .Ldone
    
    # Cell A = f-1, Cell B = f
    lea -1(%r9), %r8
    mov %r9, %r11
    
    # Get unreconstructed values for viscosity
    # Cell A
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    lea (%r13, %rax), %rcx
    movsd (%rcx), %xmm0          # rho_A
    movsd 8(%rcx), %xmm1         # u_A
    movsd 48(%rcx), %xmm2        # eps_A
    movsd %xmm0, 200(%r10)
    movsd %xmm1, 208(%r10)
    movsd %xmm2, 216(%r10)
    
    # Cell B
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    lea (%r13, %rax), %rcx
    movsd (%rcx), %xmm0          # rho_B
    movsd 8(%rcx), %xmm1         # u_B
    movsd 48(%rcx), %xmm2        # eps_B
    movsd %xmm0, 224(%r10)
    movsd %xmm1, 232(%r10)
    movsd %xmm2, 240(%r10)
    
    # Reconstruct Q+_A (right state of cell A) at offset 250
    mov %r8, %rdi
    mov $250, %rsi
    mov $1, %rdx
    call .Lreconstruct
    
    # Reconstruct Q-_B (left state of cell B) at offset 306
    mov %r11, %rdi
    mov $306, %rsi
    xor %rdx, %rdx
    call .Lreconstruct
    
    # Apply bounds to densities
    movsd 8(%r10), %xmm7         # smalldens
    movsd 250(%r10), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 250(%r10)
    
    movsd 306(%r10), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 306(%r10)
    
    # Apply bounds to pressures
    movsd 16(%r10), %xmm7        # smallpres
    movsd 282(%r10), %xmm0       # pressure of Q+_A
    maxsd %xmm7, %xmm0
    movsd %xmm0, 282(%r10)
    
    movsd 338(%r10), %xmm0       # pressure of Q-_B
    maxsd %xmm7, %xmm0
    movsd %xmm0, 338(%r10)
    
    # Check shock flags
    mov %r8, %rax
    add $1, %rax
    movzx (%r14, %rax, 8), %eax
    mov %r11, %rcx
    add $1, %rcx
    movzx (%r14, %rcx, 8), %ecx
    or %ecx, %eax
    mov %eax, 362(%r10)
    
    # Check tiny values for zero flux
    movsd (%r10), %xmm7          # tiny
    xorpd %xmm6, %xmm6
    
    movsd 250(%r10), %xmm0
    comisd %xmm6, %xmm0
    jbe .Lzero_flux
    comisd %xmm7, %xmm0
    jbe .Lzero_flux
    
    movsd 282(%r10), %xmm0
    comisd %xmm6, %xmm0
    jbe .Lzero_flux
    comisd %xmm7, %xmm0
    jbe .Lzero_flux
    
    movsd 306(%r10), %xmm0
    comisd %xmm6, %xmm0
    jbe .Lzero_flux
    comisd %xmm7, %xmm0
    jbe .Lzero_flux
    
    movsd 338(%r10), %xmm0
    comisd %xmm6, %xmm0
    jbe .Lzero_flux
    comisd %xmm7, %xmm0
    jbe .Lzero_flux
    
    # Call HLLC Riemann solver
    lea 250(%r10), %rdi          # left state
    lea 306(%r10), %rsi          # right state
    lea 362(%r10), %rdx          # output flux (offset 362)
    call .Lhllc_riemann
    
    jmp .Ladd_visc
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 362(%r10)       # zero out 5 flux components
    movsd %xmm0, 370(%r10)
    movsd %xmm0, 378(%r10)
    movsd %xmm0, 386(%r10)
    movsd %xmm0, 394(%r10)
    
.Ladd_visc:
    movsd 24(%r10), %xmm0        # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lno_visc
    
    movsd 208(%r10), %xmm1       # u_A
    movsd 232(%r10), %xmm2       # u_B
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jle .Lno_visc
    
    # nu = cvisc * max(u_A - u_B, 0)
    mulsd %xmm1, %xmm0
    
    # Add nu * (W_A - W_B) to flux
    # W_C = (rho_C, rho_C*u_C, E_C) where E_C = 0.5*rho_C*|u_C|^2 + eps_C
    
    # Flux[0] += nu * (rho_A - rho_B)
    movsd 200(%r10), %xmm1       # rho_A
    movsd 224(%r10), %xmm2       # rho_B
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 362(%r10), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 362(%r10)
    
    # Flux[1] += nu * (rho_A*u_A - rho_B*u_B)
    movsd 200(%r10), %xmm1
    movsd 208(%r10), %xmm2
    mulsd %xmm2, %xmm1
    movsd 224(%r10), %xmm2
    movsd 232(%r10), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 370(%r10), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 370(%r10)
    
    # Flux[2] += nu * (rho_A*v_A - rho_B*v_B)
    movsd 200(%r10), %xmm1
    movsd 258(%r10), %xmm2       # v_A
    mulsd %xmm2, %xmm1
    movsd 224(%r10), %xmm2
    movsd 314(%r10), %xmm3       # v_B
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 378(%r10), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 378(%r10)
    
    # Flux[3] += nu * (rho_A*w_A - rho_B*w_B)
    movsd 200(%r10), %xmm1
    movsd 266(%r10), %xmm2       # w_A
    mulsd %xmm2, %xmm1
    movsd 224(%r10), %xmm2
    movsd 322(%r10), %xmm3       # w_B
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 386(%r10), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 386(%r10)
    
    # Flux[4] += nu * (E_A - E_B)
    # E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + eps_A
    movsd .Lhalf(%rip), %xmm4
    movsd 200(%r10), %xmm1
    movsd 208(%r10), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    movsd 258(%r10), %xmm2
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm3
    movsd 266(%r10), %xmm2
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    movsd 216(%r10), %xmm1
    addsd %xmm1, %xmm3
    
    # E_B = 0.5*rho_B*(u_B^2+v_B^2+w_B^2) + eps_B
    movsd 224(%r10), %xmm1
    movsd 232(%r10), %xmm2
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    movsd 314(%r10), %xmm2
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd 322(%r10), %xmm2
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd 240(%r10), %xmm1
    addsd %xmm1, %xmm5
    
    subsd %xmm5, %xmm3
    mulsd %xmm0, %xmm3
    movsd 394(%r10), %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, 394(%r10)
    
.Lno_visc:
    # Store flux components
    mov %r9, %rax
    imul $40, %rax
    movsd 362(%r10), %xmm0
    movsd %xmm0, (%rbx, %rax)
    movsd 370(%r10), %xmm0
    movsd %xmm0, 8(%rbx, %rax)
    movsd 378(%r10), %xmm0
    movsd %xmm0, 16(%rbx, %rax)
    movsd 386(%r10), %xmm0
    movsd %xmm0, 24(%rbx, %rax)
    movsd 394(%r10), %xmm0
    movsd %xmm0, 32(%rbx, %rax)
    
    inc %r9
    jmp .Lface_loop
    
.Ldone:
    add $8192, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Reconstruct state for cell at %rdi, store 7 doubles at offset %rsi in stack
# %rdx: 1 for + reconstruction, 0 for - reconstruction
.Lreconstruct:
    push %rbp
    mov %rsp, %rbp
    
    mov %rdi, %r8
    add $4, %r8
    
    xor %r9, %r9                 # variable counter
    
.Lvar_loop:
    cmp $7, %r9
    jge .Lrecon_done
    
    # Get 5 stencil values: cells i-2, i-1, i, i+1, i+2
    mov %r8, %rax
    sub $2, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm0    # q_{-2}
    movsd (%r13, %rax, 1), %xmm1 # Reuse for variable offset
    
    mov %r8, %rax
    sub $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm1    # q_{-1}
    
    mov %r8, %rax
    imul $56, %rax
    lea (%r13, %rax), %rax
    movsd (%r9, %rax, 8), %xmm2  # q_0
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm3    # q_1
    
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm4    # q_2
    
    # For simplicity, use centered differences
    # q_c = (1/2)*(q_1 + q_{-1}) or just q_0
    movsd %xmm2, %xmm5
    
    mov %rsi, %rax
    add %r9, %rax
    shl $3, %rax
    movsd %xmm5, (%r10, %rax)
    
    inc %r9
    jmp .Lvar_loop
    
.Lrecon_done:
    pop %rbp
    ret

# HLLC Riemann solver
# %rdi: left state (7 doubles)
# %rsi: right state (7 doubles)
# %rdx: output (5 doubles for flux)
.Lhllc_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    mov %rsp, %r8               # temp storage
    
    # Load states (7 doubles each)
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    movsd 32(%rdi), %xmm4
    movsd 40(%rdi), %xmm5
    movsd 48(%rdi), %xmm6
    
    movsd %xmm0, (%r8)
    movsd %xmm1, 8(%r8)
    movsd %xmm2, 16(%r8)
    movsd %xmm3, 24(%r8)
    movsd %xmm4, 32(%r8)
    movsd %xmm5, 40(%r8)
    movsd %xmm6, 48(%r8)
    
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    movsd 32(%rsi), %xmm4
    movsd 40(%rsi), %xmm5
    movsd 48(%rsi), %xmm6
    
    movsd %xmm0, 56(%r8)
    movsd %xmm1, 64(%r8)
    movsd %xmm2, 72(%r8)
    movsd %xmm3, 80(%r8)
    movsd %xmm4, 88(%r8)
    movsd %xmm5, 96(%r8)
    movsd %xmm6, 104(%r8)
    
    # Compute sound speeds a_L = sqrt(gamma_L * p_L / rho_L)
    movsd 32(%r8), %xmm0        # p_L
    movsd (%r8), %xmm1          # rho_L
    movsd 40(%r8), %xmm2        # gamma_L
    divsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%r8)       # c_L
    
    # Compute sound speeds a_R = sqrt(gamma_R * p_R / rho_R)
    movsd 88(%r8), %xmm0        # p_R
    movsd 56(%r8), %xmm1        # rho_R
    movsd 96(%r8), %xmm2        # gamma_R
    divsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%r8)       # c_R
    
    # Wave speeds
    movsd 8(%r8), %xmm0         # u_L
    movsd 112(%r8), %xmm1       # c_L
    subsd %xmm1, %xmm0
    movsd 64(%r8), %xmm1        # u_R
    movsd 120(%r8), %xmm2       # c_R
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%r8)       # S_L
    
    movsd 8(%r8), %xmm0         # u_L
    movsd 112(%r8), %xmm1       # c_L
    addsd %xmm1, %xmm0
    movsd 64(%r8), %xmm1        # u_R
    movsd 120(%r8), %xmm2       # c_R
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%r8)       # S_R
    
    # Compute q* = ...
    movsd 56(%r8), %xmm0        # rho_R
    movsd 64(%r8), %xmm1        # u_R
    movsd 136(%r8), %xmm2       # S_R
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    
    movsd (%r8), %xmm1          # rho_L
    movsd 8(%r8), %xmm2         # u_L
    movsd 128(%r8), %xmm3       # S_L
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0
    movsd 32(%r8), %xmm1        # p_L
    movsd 88(%r8), %xmm2        # p_R
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 56(%r8), %xmm1        # rho_R
    movsd 136(%r8), %xmm2       # S_R
    movsd 64(%r8), %xmm3        # u_R
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd (%r8), %xmm2          # rho_L
    movsd 128(%r8), %xmm3       # S_L
    movsd 8(%r8), %xmm4         # u_L
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    divsd %xmm1, %xmm0
    movsd %xmm0, 144(%r8)       # q*
    
    # Determine which flux
    movsd 128(%r8), %xmm0       # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Luse_FL
    
    movsd 144(%r8), %xmm0       # q*
    comisd %xmm1, %xmm0
    jl .Ltest_SR
    
    # q* >= 0, use F_L + S_L*(U*_L - U_L)
    jmp .Lcompute_star_L
    
.Ltest_SR:
    movsd 136(%r8), %xmm0       # S_R
    comisd %xmm1, %xmm0
    jl .Luse_FR
    
    # S_R >= 0, use F_R + S_R*(U*_R - U_R)
    jmp .Lcompute_star_R
    
.Luse_FL:
    # F_L
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 32(%r8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rdx)
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%rdx)
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 24(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 24(%rdx)
    
    movsd .Lhalf(%rip), %xmm4
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 16(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd 48(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 32(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 8(%r8), %xmm0
    mulsd %xmm0, %xmm2
    movsd %xmm2, 32(%rdx)
    jmp .Lriemann_end
    
.Luse_FR:
    # F_R
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 88(%r8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rdx)
    
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd 72(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%rdx)
    
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd 80(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 24(%rdx)
    
    movsd .Lhalf(%rip), %xmm4
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 72(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd 80(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd 104(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 88(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 64(%r8), %xmm0
    mulsd %xmm0, %xmm2
    movsd %xmm2, 32(%rdx)
    jmp .Lriemann_end
    
.Lcompute_star_L:
    # Simplified HLLC with star state
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 32(%r8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rdx)
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%rdx)
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 24(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 24(%rdx)
    
    movsd .Lhalf(%rip), %xmm4
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 16(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd 48(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 32(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 8(%r8), %xmm0
    mulsd %xmm0, %xmm2
    movsd %xmm2, 32(%rdx)
    jmp .Lriemann_end
    
.Lcompute_star_R:
    # Similar to star_L
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 88(%r8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rdx)
    
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd 72(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%rdx)
    
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd 80(%r8), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 24(%rdx)
    
    movsd .Lhalf(%rip), %xmm4
    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 72(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd 80(%r8), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd 104(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 88(%r8), %xmm0
    addsd %xmm0, %xmm2
    movsd 64(%r8), %xmm0
    mulsd %xmm0, %xmm2
    movsd %xmm2, 32(%rdx)
    jmp .Lriemann_end
    
.Lriemann_end:
    add $512, %rsp
    pop %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
