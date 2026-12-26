.section .text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Save parameters
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    mov %r8, %rbx            # flux
    
    # Step 1: Flattening coefficients
    # Store flattening coefficients at -256(%rbp) to -256-8*n(%rbp)
    mov $-1, %rcx            # c = -1
    
.flattening_loop:
    cmp %r12, %rcx
    jg .flattening_done
    
    # Compute offset: base index is c+3, multiply by 7 doubles = multiply by 56
    mov %rcx, %rax
    add $3, %rax             # c+3
    imul $56, %rax           # offset in bytes for cell c
    
    # Load pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    # Each pressure is at offset 32 bytes from cell start (index 4 * 8)
    movsd 32-112(%r13,%rax), %xmm9    # p[c-2] at offset -112
    movsd 32-56(%r13,%rax), %xmm10   # p[c-1] at offset -56
    movsd 32(%r13,%rax), %xmm11      # p[c]
    movsd 32+56(%r13,%rax), %xmm12   # p[c+1] at offset +56
    movsd 32+112(%r13,%rax), %xmm13  # p[c+2] at offset +112
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm12, %xmm0
    subsd %xmm10, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    
    # p2m2 = |p[c+2] - p[c-2]|
    movsd %xmm13, %xmm1
    subsd %xmm9, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    
    # b = d / max(p2m2, 1e-99)
    movsd .LC_1e_99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm0, %xmm14      # save d
    divsd %xmm2, %xmm0       # b = d / max(p2m2, 1e-99)
    
    # z = d / (gamma * p[c])
    movsd 40(%r13,%rax), %xmm3       # gamma
    mulsd %xmm11, %xmm3
    movsd %xmm14, %xmm1
    divsd %xmm3, %xmm1       # z = d / (gamma * p[c])
    
    # Check if u[c+1] < u[c]
    movsd 8(%r13,%rax), %xmm2        # u[c]
    movsd 8+56(%r13,%rax), %xmm3     # u[c+1]
    comisd %xmm2, %xmm3
    jb .flatten_steep_gradient
    
    # u[c+1] >= u[c], coefficient = 1.0
    movsd .LC_one(%rip), %xmm4
    jmp .flatten_store_coeff
    
.flatten_steep_gradient:
    # u[c+1] < u[c], compute coefficient
    # coeff = max(max((0.85 - b)/0.10, (0.75 - z)/0.50), 0) capped at 1
    
    movsd .LC_0p85(%rip), %xmm2
    subsd %xmm0, %xmm2       # 0.85 - b
    movsd .LC_0p10(%rip), %xmm3
    divsd %xmm3, %xmm2       # (0.85 - b) / 0.10
    maxsd .LC_zero(%rip), %xmm2
    minsd .LC_one(%rip), %xmm2
    
    movsd .LC_0p75(%rip), %xmm3
    subsd %xmm1, %xmm3       # 0.75 - z
    movsd .LC_0p50(%rip), %xmm4
    divsd %xmm4, %xmm3       # (0.75 - z) / 0.50
    minsd .LC_one(%rip), %xmm3
    
    maxsd %xmm3, %xmm2       # max of the two expressions
    movsd %xmm2, %xmm4
    
.flatten_store_coeff:
    # Store coefficient at offset -256 - 8*(c+1)
    mov %rcx, %rdx
    add $1, %rdx             # c+1
    mov $-256, %rsi
    sub %rdx, %rsi
    imul $8, %rsi
    movsd %xmm4, (%rbp,%rsi)
    
    inc %rcx
    jmp .flattening_loop
    
.flattening_done:
    # Step 2: Reconstruction - simplified approach
    # For now, use cell values directly as face values
    
    # Step 3: Riemann solver for each face
    mov $0, %rcx             # face f = 0
    
.riemann_loop:
    cmp %r12, %rcx
    jg .riemann_done
    
    # Face f is between cells f-1 and f
    # Get left state from cell f-1
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax             # f-1+3
    imul $56, %rax           # offset for cell f-1
    
    movsd (%r13,%rax), %xmm0         # rho_L
    movsd 8(%r13,%rax), %xmm1        # u_L
    movsd 16(%r13,%rax), %xmm2       # v_L
    movsd 24(%r13,%rax), %xmm3       # w_L
    movsd 32(%r13,%rax), %xmm4       # p_L
    movsd 40(%r13,%rax), %xmm5       # gamma_L
    movsd 48(%r13,%rax), %xmm6       # e_L
    
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movsd %xmm4, -72(%rbp)
    movsd %xmm5, -80(%rbp)
    movsd %xmm6, -88(%rbp)
    
    # Get right state from cell f
    mov %rcx, %rax
    add $3, %rax             # f+3
    imul $56, %rax           # offset for cell f
    
    movsd (%r13,%rax), %xmm0         # rho_R
    movsd 8(%r13,%rax), %xmm1        # u_R
    movsd 16(%r13,%rax), %xmm2       # v_R
    movsd 24(%r13,%rax), %xmm3       # w_R
    movsd 32(%r13,%rax), %xmm4       # p_R
    movsd 40(%r13,%rax), %xmm5       # gamma_R
    movsd 48(%r13,%rax), %xmm6       # e_R
    
    movsd %xmm0, -96(%rbp)
    movsd %xmm1, -104(%rbp)
    movsd %xmm2, -112(%rbp)
    movsd %xmm3, -120(%rbp)
    movsd %xmm4, -128(%rbp)
    movsd %xmm5, -136(%rbp)
    movsd %xmm6, -144(%rbp)
    
    # Check tiny condition
    movsd -40(%rbp), %xmm7
    movsd -96(%rbp), %xmm8
    minsd %xmm8, %xmm7
    movsd -72(%rbp), %xmm8
    minsd %xmm8, %xmm7
    movsd -128(%rbp), %xmm8
    minsd %xmm8, %xmm7
    
    movsd -8(%rbp), %xmm8
    comisd %xmm7, %xmm8
    ja .riemann_zero_flux
    
    # Compute sound speeds
    movsd -80(%rbp), %xmm0   # gamma_L
    mulsd -72(%rbp), %xmm0   # gamma_L * p_L
    movsd -40(%rbp), %xmm7   # rho_L
    divsd %xmm7, %xmm0       # (gamma_L * p_L) / rho_L
    sqrtsd %xmm0, %xmm0      # c_L
    
    movsd -136(%rbp), %xmm7  # gamma_R
    mulsd -128(%rbp), %xmm7  # gamma_R * p_R
    movsd -96(%rbp), %xmm8   # rho_R
    divsd %xmm8, %xmm7       # (gamma_R * p_R) / rho_R
    sqrtsd %xmm7, %xmm7      # c_R
    
    # Wave speeds
    movsd -48(%rbp), %xmm1   # u_L
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2       # u_L - c_L
    
    movsd -104(%rbp), %xmm3  # u_R
    movsd %xmm3, %xmm4
    subsd %xmm7, %xmm4       # u_R - c_R
    
    minsd %xmm4, %xmm2       # SL
    movsd %xmm2, -152(%rbp)
    
    movsd %xmm1, %xmm2
    addsd %xmm0, %xmm2       # u_L + c_L
    
    movsd %xmm3, %xmm4
    addsd %xmm7, %xmm4       # u_R + c_R
    
    maxsd %xmm4, %xmm2       # SR
    movsd %xmm2, -160(%rbp)
    
    # Compute conserved vectors and physical fluxes
    movsd -40(%rbp), %xmm0   # rho_L
    movsd -48(%rbp), %xmm1   # u_L
    
    # Physical flux left: (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       # rho_L * u_L
    movsd %xmm2, -168(%rbp)  # mass flux L
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2       # rho_L * u_L^2
    movsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2       # rho_L * u_L^2 + p_L
    movsd %xmm2, -176(%rbp)  # x-momentum flux L
    
    movsd -56(%rbp), %xmm2   # v_L
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3       # rho_L * u_L * v_L
    movsd %xmm3, -184(%rbp)  # y-momentum flux L
    
    movsd -64(%rbp), %xmm2   # w_L
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3       # rho_L * u_L * w_L
    movsd %xmm3, -192(%rbp)  # z-momentum flux L
    
    # Energy flux L: (E + p) * u_L where E = rho*(u^2+v^2+w^2)/2 + e
    movsd -48(%rbp), %xmm2   # u_L
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3       # u_L^2
    movsd -56(%rbp), %xmm2   # v_L
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4       # v_L^2
    addsd %xmm4, %xmm3
    movsd -64(%rbp), %xmm2   # w_L
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4       # w_L^2
    addsd %xmm4, %xmm3       # u_L^2+v_L^2+w_L^2
    mulsd .LC_half(%rip), %xmm3
    mulsd %xmm0, %xmm3       # rho_L*(u_L^2+v_L^2+w_L^2)/2
    addsd -88(%rbp), %xmm3   # E_L = kinetic + internal
    addsd -72(%rbp), %xmm3   # E_L + p_L
    mulsd -48(%rbp), %xmm3   # (E_L + p_L) * u_L
    movsd %xmm3, -200(%rbp)  # energy flux L
    
    # Similar for right side
    movsd -96(%rbp), %xmm0   # rho_R
    movsd -104(%rbp), %xmm1  # u_R
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       # rho_R * u_R
    movsd %xmm2, -208(%rbp)  # mass flux R
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2       # rho_R * u_R^2
    movsd -128(%rbp), %xmm3
    addsd %xmm3, %xmm2       # rho_R * u_R^2 + p_R
    movsd %xmm2, -216(%rbp)  # x-momentum flux R
    
    movsd -112(%rbp), %xmm2  # v_R
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3       # rho_R * u_R * v_R
    movsd %xmm3, -224(%rbp)  # y-momentum flux R
    
    movsd -120(%rbp), %xmm2  # w_R
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3       # rho_R * u_R * w_R
    movsd %xmm3, -232(%rbp)  # z-momentum flux R
    
    movsd -104(%rbp), %xmm2  # u_R
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3       # u_R^2
    movsd -112(%rbp), %xmm2  # v_R
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4       # v_R^2
    addsd %xmm4, %xmm3
    movsd -120(%rbp), %xmm2  # w_R
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4       # w_R^2
    addsd %xmm4, %xmm3       # u_R^2+v_R^2+w_R^2
    mulsd .LC_half(%rip), %xmm3
    mulsd %xmm0, %xmm3       # rho_R*(u_R^2+v_R^2+w_R^2)/2
    addsd -144(%rbp), %xmm3  # E_R = kinetic + internal
    addsd -128(%rbp), %xmm3  # E_R + p_R
    mulsd -104(%rbp), %xmm3  # (E_R + p_R) * u_R
    movsd %xmm3, -240(%rbp)  # energy flux R
    
    # HLL flux selection
    movsd -152(%rbp), %xmm0  # SL
    movsd -160(%rbp), %xmm1  # SR
    movsd .LC_zero(%rip), %xmm2
    
    comisd %xmm0, %xmm2
    jae .riemann_use_left
    
    comisd %xmm1, %xmm2
    jb .riemann_use_right
    
    # Use HLL average
    movsd -168(%rbp), %xmm2  # flux_L[0]
    movsd -208(%rbp), %xmm3  # flux_R[0]
    subsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm4   # rho_R
    movsd -40(%rbp), %xmm5   # rho_L
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm0, %xmm1
    divsd %xmm1, %xmm2
    
    jmp .riemann_store_flux
    
.riemann_use_left:
    movsd -168(%rbp), %xmm2
    jmp .riemann_store_flux
    
.riemann_use_right:
    movsd -208(%rbp), %xmm2
    
.riemann_store_flux:
    # Store to flux array at offset 5*f
    mov %rcx, %rax
    imul $40, %rax           # 5 * 8 * f
    movsd %xmm2, (%rbx,%rax)
    
    movsd -176(%rbp), %xmm2
    movsd -216(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm4
    movsd -40(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd -152(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    movsd -160(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    movsd -160(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 8(%rbx,%rax)
    
    movsd -184(%rbp), %xmm2
    movsd -224(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm4
    movsd -40(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd -152(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    movsd -160(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    movsd -160(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 16(%rbx,%rax)
    
    movsd -192(%rbp), %xmm2
    movsd -232(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm4
    movsd -40(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd -152(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    movsd -160(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    movsd -160(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 24(%rbx,%rax)
    
    movsd -200(%rbp), %xmm2
    movsd -240(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm4
    movsd -40(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd -152(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    movsd -160(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    movsd -160(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 32(%rbx,%rax)
    
    jmp .riemann_next
    
.riemann_zero_flux:
    mov %rcx, %rax
    imul $40, %rax
    movsd .LC_zero(%rip), %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.riemann_next:
    inc %rcx
    jmp .riemann_loop
    
.riemann_done:
    # Step 4: Viscosity
    movsd -32(%rbp), %xmm0
    comisd .LC_zero(%rip), %xmm0
    je .viscosity_done
    
    mov $0, %rcx
    
.viscosity_loop:
    cmp %r12, %rcx
    jge .viscosity_done
    
    # nu = cvisc * max(u_A - u_B, 0)
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm0   # u_A (cell f-1)
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1   # u_B (cell f)
    
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2          # u_A - u_B
    maxsd .LC_zero(%rip), %xmm2 # max with 0
    movsd -32(%rbp), %xmm3
    mulsd %xmm3, %xmm2          # nu
    
    # Get cell indices for offset
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    
    # Compute conserved vector A
    movsd (%r13,%rax), %xmm0     # rho_A
    movsd 8(%r13,%rax), %xmm1    # u_A
    movsd 16(%r13,%rax), %xmm3   # v_A
    movsd 24(%r13,%rax), %xmm4   # w_A
    movsd 48(%r13,%rax), %xmm5   # e_A
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd %xmm4, %xmm11
    addsd %xmm11, %xmm10
    mulsd .LC_half(%rip), %xmm10
    mulsd %xmm0, %xmm10
    addsd %xmm5, %xmm10
    
    # Compute conserved vector B
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm11    # rho_B
    movsd 8(%r13,%rax), %xmm12   # u_B
    movsd 16(%r13,%rax), %xmm13  # v_B
    movsd 24(%r13,%rax), %xmm14  # w_B
    movsd 48(%r13,%rax), %xmm15  # e_B
    
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm5
    mulsd %xmm13, %xmm5
    addsd %xmm5, %xmm0
    movsd %xmm14, %xmm5
    mulsd %xmm14, %xmm5
    addsd %xmm5, %xmm0
    mulsd .LC_half(%rip), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm15, %xmm0          # E_B
    
    # Add viscous contribution: nu * (cons_A - cons_B)
    mov %rcx, %rax
    imul $40, %rax
    
    movsd (%rbx,%rax), %xmm5
    movsd %xmm2, %xmm15
    mulsd %xmm6, %xmm15
    subsd %xmm11, %xmm15
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm5
    movsd %xmm5, (%rbx,%rax)
    
    movsd %xmm2, %xmm15
    movsd -32(%rbp), %xmm2
    movsd 8(%r13), %xmm5        # Get u_A again from proper offset
    
    inc %rcx
    jmp .viscosity_loop
    
.viscosity_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC_zero:           .double 0.0
.LC_one:            .double 1.0
.LC_half:           .double 0.5
.LC_1e_36:          .double 1e-36
.LC_1e_99:          .double 1e-99
.LC_0p85:           .double 0.85
.LC_0p75:           .double 0.75
.LC_0p10:           .double 0.10
.LC_0p50:           .double 0.50
.LC_abs_mask:       .quad 0x7fffffffffffffff
                    .quad 0x7fffffffffffffff
