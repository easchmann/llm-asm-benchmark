.section .text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    mov %r8, -72(%rbp)
    
    mov $0, %r12              # f = 0 (face counter)
    mov -8(%rbp), %rax
    inc %rax                  # n+1 faces
    mov %rax, -80(%rbp)       # max faces
    
    # Main face flux loop
    xor %r12, %r12
    
.face_loop:
    mov -80(%rbp), %rax
    cmp %r12, %rax
    jle .faces_done
    
    # Face f = r12 between cells A = f-1 and B = f
    mov %r12, %r13
    dec %r13              # A
    mov %r12, %r14       # B
    
    # Reconstruct states (simplified: use cell values directly)
    mov %r13, %rax
    call .reconstruct_left_state
    movsd %xmm0, -88(%rbp)   # rho_L
    movsd %xmm1, -96(%rbp)   # u_L
    movsd %xmm2, -104(%rbp)  # v_L
    movsd %xmm3, -112(%rbp)  # w_L
    movsd %xmm4, -120(%rbp)  # p_L
    movsd %xmm5, -128(%rbp)  # gamma_L
    movsd %xmm6, -136(%rbp)  # eps_L
    
    mov %r14, %rax
    call .reconstruct_right_state
    movsd %xmm0, -144(%rbp)  # rho_R
    movsd %xmm1, -152(%rbp)  # u_R
    movsd %xmm2, -160(%rbp)  # v_R
    movsd %xmm3, -168(%rbp)  # w_R
    movsd %xmm4, -176(%rbp)  # p_R
    movsd %xmm5, -184(%rbp)  # gamma_R
    movsd %xmm6, -192(%rbp)  # eps_R
    
    # Apply pressure/density floors
    movsd -48(%rbp), %xmm0   # smalldens
    movsd -88(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)
    
    movsd -48(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -144(%rbp)
    
    movsd -56(%rbp), %xmm0   # smallpres
    movsd -120(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)
    
    movsd -56(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    
    # Check for tiny values
    movsd -40(%rbp), %xmm7   # tiny
    pxor %xmm0, %xmm0
    
    movsd -88(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .zero_flux
    
    movsd -144(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .zero_flux
    
    movsd -120(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .zero_flux
    
    movsd -176(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .zero_flux
    
    # Riemann solve
    call .riemann_solve
    
    # Store flux components
    movsd %xmm0, -200(%rbp)  # F[0]
    movsd %xmm1, -208(%rbp)  # F[1]
    movsd %xmm2, -216(%rbp)  # F[2]
    movsd %xmm3, -224(%rbp)  # F[3]
    movsd %xmm4, -232(%rbp)  # F[4]
    
    jmp .add_visc
    
.zero_flux:
    pxor %xmm0, %xmm0
    movsd %xmm0, -200(%rbp)
    movsd %xmm0, -208(%rbp)
    movsd %xmm0, -216(%rbp)
    movsd %xmm0, -224(%rbp)
    movsd %xmm0, -232(%rbp)
    
.add_visc:
    # Artificial viscosity (simplified: skipped for now)
    
    # Write flux
    mov -72(%rbp), %rax
    mov %r12, %rbx
    imul $5, %rbx
    imul $8, %rbx
    
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%rax,%rbx)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 8(%rax,%rbx)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 16(%rax,%rbx)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 24(%rax,%rbx)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%rbx)
    
    inc %r12
    jmp .face_loop
    
.faces_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Get cell value q[7*(i+4)+v]
# Input: rax = i, rsi = q base, r8 = v
# Output: xmm0
.get_cell_value:
    add $4, %rax
    imul $7, %rax
    add %r8, %rax
    movsd (%rsi,%rax,8), %xmm0
    ret

# Reconstruct left state for cell i
# Input: rax = i
# Output: xmm0-6 = rho, u, v, w, p, gamma, eps
.reconstruct_left_state:
    push %rax
    mov -16(%rbp), %rsi
    
    # Get density (v=0)
    mov (%rsp), %rax
    xor %r8, %r8
    call .get_cell_value
    movsd %xmm0, %xmm0
    
    # Get u velocity (v=1)
    mov (%rsp), %rax
    mov $1, %r8
    call .get_cell_value
    movsd %xmm0, %xmm1
    
    # Get v velocity (v=2)
    mov (%rsp), %rax
    mov $2, %r8
    call .get_cell_value
    movsd %xmm0, %xmm2
    
    # Get w velocity (v=3)
    mov (%rsp), %rax
    mov $3, %r8
    call .get_cell_value
    movsd %xmm0, %xmm3
    
    # Get pressure (v=4)
    mov (%rsp), %rax
    mov $4, %r8
    call .get_cell_value
    movsd %xmm0, %xmm4
    
    # Get gamma (v=5)
    mov (%rsp), %rax
    mov $5, %r8
    call .get_cell_value
    movsd %xmm0, %xmm5
    
    # Get eps (v=6)
    mov (%rsp), %rax
    mov $6, %r8
    call .get_cell_value
    movsd %xmm0, %xmm6
    
    pop %rax
    ret

# Reconstruct right state for cell i
# Input: rax = i
# Output: xmm0-6 = rho, u, v, w, p, gamma, eps
.reconstruct_right_state:
    # For now, same as left (0-order reconstruction)
    push %rax
    mov -16(%rbp), %rsi
    
    mov (%rsp), %rax
    xor %r8, %r8
    call .get_cell_value
    movsd %xmm0, %xmm0
    
    mov (%rsp), %rax
    mov $1, %r8
    call .get_cell_value
    movsd %xmm0, %xmm1
    
    mov (%rsp), %rax
    mov $2, %r8
    call .get_cell_value
    movsd %xmm0, %xmm2
    
    mov (%rsp), %rax
    mov $3, %r8
    call .get_cell_value
    movsd %xmm0, %xmm3
    
    mov (%rsp), %rax
    mov $4, %r8
    call .get_cell_value
    movsd %xmm0, %xmm4
    
    mov (%rsp), %rax
    mov $5, %r8
    call .get_cell_value
    movsd %xmm0, %xmm5
    
    mov (%rsp), %rax
    mov $6, %r8
    call .get_cell_value
    movsd %xmm0, %xmm6
    
    pop %rax
    ret

# Riemann solver HLL
.riemann_solve:
    # Load state variables
    movsd -88(%rbp), %xmm5   # rho_L
    movsd -96(%rbp), %xmm6   # u_L
    movsd -120(%rbp), %xmm7  # p_L
    movsd -128(%rbp), %xmm8  # gamma_L
    movsd -136(%rbp), %xmm9  # eps_L
    
    movsd -144(%rbp), %xmm10 # rho_R
    movsd -152(%rbp), %xmm11 # u_R
    movsd -176(%rbp), %xmm12 # p_R
    movsd -184(%rbp), %xmm13 # gamma_R
    movsd -192(%rbp), %xmm14 # eps_R
    
    # Compute sound speeds c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm8, %xmm0
    mulsd %xmm7, %xmm0
    divsd %xmm5, %xmm0
    sqrtsd %xmm0, %xmm0      # c_L
    movsd %xmm0, -240(%rbp)
    
    # Compute sound speeds c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm10, %xmm0
    sqrtsd %xmm0, %xmm0      # c_R
    movsd %xmm0, -248(%rbp)
    
    # Compute S_L = min(u_L - c_L, u_R - c_R)
    movsd -240(%rbp), %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm0, %xmm1
    movsd -248(%rbp), %xmm0
    movsd %xmm11, %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    movsd %xmm3, -256(%rbp)  # S_L
    
    # Compute S_R = max(u_L + c_L, u_R + c_R)
    movsd -240(%rbp), %xmm0
    movsd %xmm6, %xmm1
    addsd %xmm0, %xmm1
    movsd -248(%rbp), %xmm0
    movsd %xmm11, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, -264(%rbp)  # S_R
    
    # Compute flux (simplified HLL)
    movsd -256(%rbp), %xmm0  # S_L
    pxor %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jae .flux_from_left
    
    movsd -264(%rbp), %xmm0  # S_R
    comisd %xmm0, %xmm1
    jae .flux_hll_both
    
    # S_R < 0, use right flux
    jmp .flux_from_right
    
.flux_from_left:
    # Use F_L
    movsd -96(%rbp), %xmm6   # u_L
    movsd -88(%rbp), %xmm0
    mulsd %xmm6, %xmm0       # rho_L * u_L
    
    movsd -120(%rbp), %xmm1  # p_L
    movsd -88(%rbp), %xmm2
    mulsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2       # rho_L * u_L * u_L
    addsd %xmm1, %xmm2       # + p_L
    
    movsd -104(%rbp), %xmm3  # v_L
    movsd -88(%rbp), %xmm4
    mulsd %xmm6, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -112(%rbp), %xmm5  # w_L
    movsd -88(%rbp), %xmm6
    mulsd -96(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    
    # Energy
    movsd -88(%rbp), %xmm5
    movsd -96(%rbp), %xmm7
    movsd -104(%rbp), %xmm8
    movsd -112(%rbp), %xmm9
    
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    
    movsd .c0_5(%rip), %xmm11
    mulsd %xmm11, %xmm10
    mulsd %xmm5, %xmm10
    movsd -136(%rbp), %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm10, %xmm11
    addsd -120(%rbp), %xmm11
    mulsd -96(%rbp), %xmm11
    
    ret
    
.flux_hll_both:
    pxor %xmm0, %xmm0
    ret
    
.flux_from_right:
    pxor %xmm0, %xmm0
    ret

.section .rodata
.align 8
.c0_5: .double 0.5
.c1: .double 1.0
