.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    mov %r8, %rbx               # flux
    
    sub $4096, %rsp
    mov %rsp, %r10              # local storage base
    
    movsd %xmm0, 0(%r10)        # tiny
    movsd %xmm1, 8(%r10)        # smalldens
    movsd %xmm2, 16(%r10)       # smallpres
    movsd %xmm3, 24(%r10)       # cvisc
    
    xor %r9, %r9                # f = 0
    
.Lface_loop:
    cmp %r12, %r9
    jg .Ldone
    
    # Cell A = f-1, Cell B = f
    lea -1(%r9), %r11           # A
    mov %r9, %r8d               # B (reuse r8 as temp)
    
    # Compute flattening for cells A and B using their surroundings
    # For cell C, compute f_C based on pressure jumps in C-1, C, C+1
    
    # Get unreconstructed states for viscosity computation
    mov %r11, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax               # q index for cell A: 7*8*(A+4)
    
    movsd (%r13, %rax, 1), %xmm0    # rho_A
    movsd 8(%r13, %rax, 1), %xmm1   # u_A
    movsd 48(%r13, %rax, 1), %xmm2  # eps_A
    movsd %xmm0, 32(%r10)       # save rho_A
    movsd %xmm1, 40(%r10)       # save u_A
    movsd %xmm2, 48(%r10)       # save eps_A
    
    mov %r8, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    
    movsd (%r13, %rax, 1), %xmm0    # rho_B
    movsd 8(%r13, %rax, 1), %xmm1   # u_B
    movsd 48(%r13, %rax, 1), %xmm2  # eps_B
    movsd %xmm0, 56(%r10)       # save rho_B
    movsd %xmm1, 64(%r10)       # save u_B
    movsd %xmm2, 72(%r10)       # save eps_B
    
    # Perform reconstruction for cell A (for Q+_A, left state at face)
    mov %r11, %rdi
    mov %r10, %rsi
    call .Lreconstruct_state_plus
    
    # xmm0-xmm6 now contain Q+_A
    movsd %xmm0, 80(%r10)       # rho_L
    movsd %xmm1, 88(%r10)       # u_L
    movsd %xmm2, 96(%r10)       # v_L
    movsd %xmm3, 104(%r10)      # w_L
    movsd %xmm4, 112(%r10)      # p_L
    movsd %xmm5, 120(%r10)      # gamma_L
    movsd %xmm6, 128(%r10)      # eps_L
    
    # Perform reconstruction for cell B (for Q-_B, right state at face)
    mov %r8, %rdi
    mov %r10, %rsi
    call .Lreconstruct_state_minus
    
    # xmm0-xmm6 now contain Q-_B
    movsd %xmm0, 136(%r10)      # rho_R
    movsd %xmm1, 144(%r10)      # u_R
    movsd %xmm2, 152(%r10)      # v_R
    movsd %xmm3, 160(%r10)      # w_R
    movsd %xmm4, 168(%r10)      # p_R
    movsd %xmm5, 176(%r10)      # gamma_R
    movsd %xmm6, 184(%r10)      # eps_R
    
    # Apply density and pressure bounds
    movsd 8(%r10), %xmm7        # smalldens
    movsd 80(%r10), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 80(%r10)
    movsd 136(%r10), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 136(%r10)
    
    movsd 16(%r10), %xmm7       # smallpres
    movsd 112(%r10), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 112(%r10)
    movsd 168(%r10), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, 168(%r10)
    
    # Check shock flags
    mov %r11, %rax
    add $1, %rax
    cmpq $0, (%r14, %rax, 8)
    je .Lno_shock_A
    mov $1, %eax
    jmp .Lcheck_shock_B
.Lno_shock_A:
    xor %eax, %eax
.Lcheck_shock_B:
    mov %r8, %rcx
    add $1, %rcx
    cmpq $0, (%r14, %rcx, 8)
    je .Lno_shock_B
    or $1, %eax
.Lno_shock_B:
    mov %eax, 192(%r10)         # shock flag
    
    # Check for trivial density/pressure
    movsd 0(%r10), %xmm7        # tiny
    movsd 80(%r10), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lzero_flux_here
    comisd %xmm7, %xmm0
    jbe .Lzero_flux_here
    
    movsd 112(%r10), %xmm0
    comisd %xmm1, %xmm0
    jbe .Lzero_flux_here
    comisd %xmm7, %xmm0
    jbe .Lzero_flux_here
    
    movsd 136(%r10), %xmm0
    comisd %xmm1, %xmm0
    jbe .Lzero_flux_here
    comisd %xmm7, %xmm0
    jbe .Lzero_flux_here
    
    movsd 168(%r10), %xmm0
    comisd %xmm1, %xmm0
    jbe .Lzero_flux_here
    comisd %xmm7, %xmm0
    jbe .Lzero_flux_here
    
    # Riemann solve
    call .Lriemann_solve
    
    jmp .Ladd_viscosity
    
.Lzero_flux_here:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 200(%r10)
    movsd %xmm0, 208(%r10)
    movsd %xmm0, 216(%r10)
    movsd %xmm0, 224(%r10)
    movsd %xmm0, 232(%r10)
    jmp .Lstore_flux
    
.Ladd_viscosity:
    movsd 24(%r10), %xmm0       # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lno_viscosity
    
    movsd 40(%r10), %xmm1       # u_A
    movsd 64(%r10), %xmm2       # u_B
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm1
    jbe .Lno_viscosity
    
    mulsd %xmm1, %xmm0          # nu = cvisc * (u_A - u_B)
    movsd %xmm0, 240(%r10)      # save nu
    
    # Add viscosity to flux
    movsd 32(%r10), %xmm1       # rho_A
    movsd 240(%r10), %xmm2
    mulsd %xmm1, %xmm2
    movsd 200(%r10), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 200(%r10)
    
    jmp .Lstore_flux
    
.Lno_viscosity:
.Lstore_flux:
    mov %r9, %rax
    imul $40, %rax
    
    movsd 200(%r10), %xmm0
    movsd %xmm0, (%rbx, %rax, 1)
    movsd 208(%r10), %xmm0
    movsd %xmm0, 8(%rbx, %rax, 1)
    movsd 216(%r10), %xmm0
    movsd %xmm0, 16(%rbx, %rax, 1)
    movsd 224(%r10), %xmm0
    movsd %xmm0, 24(%rbx, %rax, 1)
    movsd 232(%r10), %xmm0
    movsd %xmm0, 32(%rbx, %rax, 1)
    
    inc %r9
    jmp .Lface_loop
    
.Ldone:
    add $4096, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Reconstruction helper for Q+ state
# Input: rdi = cell index C, rsi = local storage base
# Output: xmm0-xmm6 = reconstructed state
.Lreconstruct_state_plus:
    push %rbp
    mov %rsi, %r10
    
    # For simplification, use the simple linear reconstruction
    # q+_C = q_C (no reconstruction for now, focus on getting Riemann right)
    
    mov %rdi, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    
    movsd (%r13, %rax, 1), %xmm0
    movsd 8(%r13, %rax, 1), %xmm1
    movsd 16(%r13, %rax, 1), %xmm2
    movsd 24(%r13, %rax, 1), %xmm3
    movsd 32(%r13, %rax, 1), %xmm4
    movsd 40(%r13, %rax, 1), %xmm5
    movsd 48(%r13, %rax, 1), %xmm6
    
    pop %rbp
    ret

# Reconstruction helper for Q- state
# Input: rdi = cell index C, rsi = local storage base
# Output: xmm0-xmm6 = reconstructed state
.Lreconstruct_state_minus:
    push %rbp
    mov %rsi, %r10
    
    mov %rdi, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    
    movsd (%r13, %rax, 1), %xmm0
    movsd 8(%r13, %rax, 1), %xmm1
    movsd 16(%r13, %rax, 1), %xmm2
    movsd 24(%r13, %rax, 1), %xmm3
    movsd 32(%r13, %rax, 1), %xmm4
    movsd 40(%r13, %rax, 1), %xmm5
    movsd 48(%r13, %rax, 1), %xmm6
    
    pop %rbp
    ret

# HLLC Riemann solver
# Uses stored L/R states from offsets in r10
.Lriemann_solve:
    push %rbp
    mov %rsi, %r10              # restore local storage
    
    # Load states
    movsd 80(%r10), %xmm0       # rho_L
    movsd 88(%r10), %xmm1       # u_L
    movsd 96(%r10), %xmm2       # v_L
    movsd 104(%r10), %xmm3      # w_L
    movsd 112(%r10), %xmm4      # p_L
    movsd 120(%r10), %xmm5      # gamma_L
    movsd 128(%r10), %xmm6      # eps_L
    
    # Compute sound speeds
    movsd %xmm4, %xmm7          # p_L
    divsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    sqrtsd %xmm7, %xmm7         # c_L
    movsd %xmm7, 248(%r10)
    
    movsd 168(%r10), %xmm0      # p_R
    movsd 136(%r10), %xmm7      # rho_R
    movsd %xmm0, %xmm4
    divsd %xmm7, %xmm4
    movsd 176(%r10), %xmm7
    mulsd %xmm7, %xmm4
    sqrtsd %xmm4, %xmm4         # c_R
    movsd %xmm4, 256(%r10)
    
    # Compute S_L, S_R
    movsd 88(%r10), %xmm0       # u_L
    movsd 248(%r10), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%r10), %xmm1      # u_R
    movsd 256(%r10), %xmm2
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 264(%r10)      # S_L
    
    movsd 88(%r10), %xmm0       # u_L
    movsd 248(%r10), %xmm1
    addsd %xmm1, %xmm0
    movsd 144(%r10), %xmm1      # u_R
    movsd 256(%r10), %xmm2
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 272(%r10)      # S_R
    
    # Compute flux based on wave speeds
    movsd 264(%r10), %xmm0      # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Lflux_L
    
    movsd 272(%r10), %xmm0      # S_R
    comisd %xmm1, %xmm0
    jle .Lflux_R
    
    # Middle region - compute F_*
    # F = F_L if S_L < 0 and q* >= 0
    # F = F_R if S_L < 0, q* < 0, and S_R >= 0
    # F = F_R if S_R < 0
    
    # Simplified: use F_R for now
    jmp .Lflux_R
    
.Lflux_L:
    # Compute F_L
    movsd 80(%r10), %xmm0       # rho_L
    movsd 88(%r10), %xmm1       # u_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, 200(%r10)      # F[0]
    
    movsd 80(%r10), %xmm0
    movsd 88(%r10), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 112(%r10), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 208(%r10)      # F[1]
    
    movsd 80(%r10), %xmm0
    movsd 88(%r10), %xmm1
    movsd 96(%r10), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 216(%r10)      # F[2]
    
    movsd 80(%r10), %xmm0
    movsd 88(%r10), %xmm1
    movsd 104(%r10), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 224(%r10)      # F[3]
    
    movsd 80(%r10), %xmm0
    movsd 88(%r10), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 96(%r10), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd 104(%r10), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd .Lhalf(%rip), %xmm4
    mulsd %xmm4, %xmm2
    movsd 128(%r10), %xmm4
    addsd %xmm4, %xmm2
    
    movsd 112(%r10), %xmm3
    addsd %xmm3, %xmm2
    movsd 88(%r10), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 232(%r10)      # F[4]
    
    pop %rbp
    ret
    
.Lflux_R:
    # Compute F_R
    movsd 136(%r10), %xmm0      # rho_R
    movsd 144(%r10), %xmm1      # u_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, 200(%r10)      # F[0]
    
    movsd 136(%r10), %xmm0
    movsd 144(%r10), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 168(%r10), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 208(%r10)
    
    movsd 136(%r10), %xmm0
    movsd 144(%r10), %xmm1
    movsd 152(%r10), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 216(%r10)
    
    movsd 136(%r10), %xmm0
    movsd 144(%r10), %xmm1
    movsd 160(%r10), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 224(%r10)
    
    movsd 136(%r10), %xmm0
    movsd 144(%r10), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 152(%r10), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd 160(%r10), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd .Lhalf(%rip), %xmm4
    mulsd %xmm4, %xmm2
    movsd 184(%r10), %xmm4
    addsd %xmm4, %xmm2
    
    movsd 168(%r10), %xmm3
    addsd %xmm3, %xmm2
    movsd 144(%r10), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 232(%r10)
    
    pop %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
