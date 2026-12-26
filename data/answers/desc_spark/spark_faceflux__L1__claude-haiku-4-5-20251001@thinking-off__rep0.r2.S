.text
.globl spark_faceflux

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $1024, %rsp
    
    mov     %rdi, %r12           # r12 = n
    mov     %rsi, %r13           # r13 = q
    mov     %rdx, %r14           # r14 = shock
    mov     %rcx, %r15           # r15 = hybrid
    mov     %r8, %rbx            # rbx = flux
    
    movsd   %xmm0, -8(%rbp)      # tiny
    movsd   %xmm1, -16(%rbp)     # smalldens
    movsd   %xmm2, -24(%rbp)     # smallpres
    movsd   %xmm3, -32(%rbp)     # cvisc
    
    # Memory layout in stack:
    # flat: -40(%rbp) + (n+2)*8
    # right_states: flat + (n+2)*8, each state is 7 doubles = 56 bytes
    # left_states: right_states + (n+2)*56
    
    lea     -40(%rbp), %rax
    mov     %rax, -48(%rbp)      # flat base
    
    # Step 1: Compute flattening coefficients
    mov     $-1, %r10            # c = -1
    
.L_flatten_loop:
    cmp     %r12, %r10
    jg      .L_flatten_end
    
    movsd   .LC_one(%rip), %xmm4 # m = 1.0
    mov     %r10, %r11           # j starts at c-1
    sub     $1, %r11
    
.L_flatten_j_loop:
    mov     %r10, %rax
    add     $2, %rax
    cmp     %rax, %r11
    jg      .L_flatten_j_end
    
    # Get pressures for d1, d2, z calculations
    mov     %r11, %rax
    sub     $1, %rax
    call    .L_get_p             # xmm5 = p[j-1]
    movsd   %xmm5, -56(%rbp)
    
    mov     %r11, %rax
    call    .L_get_p             # xmm5 = p[j]
    movsd   %xmm5, -64(%rbp)
    
    mov     %r11, %rax
    add     $1, %rax
    call    .L_get_p             # xmm5 = p[j+1]
    movsd   %xmm5, -72(%rbp)
    
    mov     %r11, %rax
    add     $2, %rax
    call    .L_get_p             # xmm5 = p[j+2]
    movsd   %xmm5, -80(%rbp)
    
    mov     %r11, %rax
    sub     $2, %rax
    call    .L_get_p             # xmm5 = p[j-2]
    movsd   %xmm5, -88(%rbp)
    
    # d1 = |p[j+1] - p[j-1]|
    movsd   -72(%rbp), %xmm5
    subsd   -56(%rbp), %xmm5
    andpd   .LC_absmask(%rip), %xmm5
    
    # d2 = |p[j+2] - p[j-2]|
    movsd   -80(%rbp), %xmm6
    subsd   -88(%rbp), %xmm6
    andpd   .LC_absmask(%rip), %xmm6
    
    # beta = d1 / max(d2, 1e-99)
    movsd   .LC_1e99(%rip), %xmm7
    maxsd   %xmm6, %xmm7
    movsd   %xmm5, %xmm8
    divsd   %xmm7, %xmm8         # xmm8 = beta
    
    # Get gamma[j]
    mov     %r11, %rax
    call    .L_get_gamma         # xmm6 = gamma[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd   -64(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   %xmm5, %xmm9
    divsd   %xmm7, %xmm9         # xmm9 = z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd   .LC_085(%rip), %xmm10
    subsd   %xmm8, %xmm10
    movsd   .LC_01(%rip), %xmm11
    divsd   %xmm11, %xmm10
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm10
    movsd   .LC_one(%rip), %xmm11
    minsd   %xmm11, %xmm10       # xmm10 = g
    
    # Get u[j+1], u[j-1]
    mov     %r11, %rax
    add     $1, %rax
    call    .L_get_u             # xmm6 = u[j+1]
    movsd   %xmm6, -96(%rbp)
    
    mov     %r11, %rax
    sub     $1, %rax
    call    .L_get_u             # xmm6 = u[j-1]
    movsd   %xmm6, -104(%rbp)
    
    # if u[j+1] < u[j-1]
    movsd   -96(%rbp), %xmm6
    comisd  -104(%rbp), %xmm6
    jae     .L_flatten_else_g
    
    # g = max(g, min(1, (0.75 - z) / 0.5))
    movsd   .LC_075(%rip), %xmm6
    subsd   %xmm9, %xmm6
    movsd   .LC_05(%rip), %xmm7
    divsd   %xmm7, %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6
    movsd   .LC_one(%rip), %xmm7
    minsd   %xmm7, %xmm6
    maxsd   %xmm6, %xmm10
    jmp     .L_flatten_endif_g
    
.L_flatten_else_g:
    movsd   .LC_one(%rip), %xmm10  # g = 1
    
.L_flatten_endif_g:
    minsd   %xmm10, %xmm4        # m = min(m, g)
    
    inc     %r11
    jmp     .L_flatten_j_loop
    
.L_flatten_j_end:
    # Store flat[c+1]
    mov     %r10, %rax
    add     $1, %rax
    mov     %rax, %rcx
    shl     $3, %rcx
    mov     -48(%rbp), %rdx
    movsd   %xmm4, (%rdx, %rcx)
    
    inc     %r10
    jmp     .L_flatten_loop
    
.L_flatten_end:
    
    # Step 2: WENO face state reconstruction
    mov     $-1, %r10            # c = -1
    
.L_faces_loop:
    cmp     %r12, %r10
    jg      .L_faces_end
    
    xor     %r11, %r11           # k = 0
    
.L_vars_loop:
    cmp     $7, %r11
    jge     .L_vars_end
    
    # Get stencil values s0..s4
    mov     %r10, %rax
    sub     $2, %rax
    call    .L_get_var
    movsd   %xmm5, -112(%rbp)    # s0
    
    mov     %r10, %rax
    sub     $1, %rax
    call    .L_get_var
    movsd   %xmm5, -120(%rbp)    # s1
    
    mov     %r10, %rax
    call    .L_get_var
    movsd   %xmm5, -128(%rbp)    # s2
    
    mov     %r10, %rax
    add     $1, %rax
    call    .L_get_var
    movsd   %xmm5, -136(%rbp)    # s3
    
    mov     %r10, %rax
    add     $2, %rax
    call    .L_get_var
    movsd   %xmm5, -144(%rbp)    # s4
    
    # Compute smoothness indicators b1, b2, b3
    call    .L_compute_smoothness
    
    movsd   -152(%rbp), %xmm8    # b1
    movsd   -160(%rbp), %xmm9    # b2
    movsd   -168(%rbp), %xmm10   # b3
    
    # tau = |b1 - b3|
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .LC_absmask(%rip), %xmm11
    movsd   %xmm11, -176(%rbp)   # tau
    
    # Compute c weights
    movsd   .LC_1e36(%rip), %xmm11
    
    movsd   %xmm8, %xmm12
    addsd   %xmm11, %xmm12
    movsd   -176(%rbp), %xmm13
    divsd   %xmm12, %xmm13
    movsd   .LC_one(%rip), %xmm12
    addsd   %xmm13, %xmm12
    movsd   %xmm12, -184(%rbp)   # c1
    
    movsd   %xmm9, %xmm12
    addsd   %xmm11, %xmm12
    movsd   -176(%rbp), %xmm13
    divsd   %xmm12, %xmm13
    movsd   .LC_one(%rip), %xmm12
    addsd   %xmm13, %xmm12
    movsd   %xmm12, -192(%rbp)   # c2
    
    movsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    movsd   -176(%rbp), %xmm13
    divsd   %xmm12, %xmm13
    movsd   .LC_one(%rip), %xmm12
    addsd   %xmm13, %xmm12
    movsd   %xmm12, -200(%rbp)   # c3
    
    # Compute right and left reconstructions
    call    .L_weno_right
    movsd   %xmm0, -208(%rbp)    # r_right
    
    call    .L_weno_left
    movsd   %xmm0, -216(%rbp)    # r_left
    
    # Apply flattening and monotonicity constraint
    mov     %r10, %rax
    add     $1, %rax
    mov     %rax, %rcx
    shl     $3, %rcx
    mov     -48(%rbp), %rdx
    movsd   (%rdx, %rcx), %xmm11 # flat[c]
    
    movsd   -208(%rbp), %xmm0    # r_right
    movsd   -128(%rbp), %xmm1    # s2
    movsd   .LC_one(%rip), %xmm2
    subsd   %xmm11, %xmm2        # 1 - flat[c]
    
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm11, %xmm0
    addsd   %xmm3, %xmm0         # r_right = flat[c]*r + (1-flat[c])*s2
    
    movsd   -216(%rbp), %xmm4
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm11, %xmm4
    addsd   %xmm3, %xmm4         # r_left = flat[c]*l + (1-flat[c])*s2
    
    # Monotonicity check: if (r - s2)*(s2 - l) <= 0
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5         # r - s2
    movsd   %xmm1, %xmm6
    subsd   %xmm4, %xmm6         # s2 - l
    mulsd   %xmm6, %xmm5         # product
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    ja      .L_no_flatten
    
    movsd   %xmm1, %xmm0
    movsd   %xmm1, %xmm4
    
.L_no_flatten:
    # Store right[c][k] and left[c][k]
    mov     %r10, %rax
    add     $1, %rax
    mov     %rax, %rcx
    imul    $56, %rcx
    add     -48(%rbp), %rcx
    add     $200, %rcx           # Offset for right_states
    mov     %r11, %rdx
    imul    $8, %rdx
    movsd   %xmm0, (%rcx, %rdx)  # right[c][k]
    
    mov     %r10, %rax
    add     $1, %rax
    mov     %rax, %rcx
    imul    $56, %rcx
    add     -48(%rbp), %rcx
    add     $600, %rcx           # Offset for left_states
    mov     %r11, %rdx
    imul    $8, %rdx
    movsd   %xmm4, (%rcx, %rdx)  # left[c][k]
    
    inc     %r11
    jmp     .L_vars_loop
    
.L_vars_end:
    inc     %r10
    jmp     .L_faces_loop
    
.L_faces_end:
    
    # Step 3-4: Riemann solver and artificial viscosity
    xor     %r10, %r10           # f = 0
    
.L_riemann_loop:
    cmp     %r12, %r10
    jg      .L_riemann_end
    
    # Get left and right states
    mov     %r10, %rax
    sub     $1, %rax
    mov     %rax, %rcx
    imul    $56, %rcx
    add     -48(%rbp), %rcx
    add     $200, %rcx           # right[f-1]
    
    mov     %r10, %rax
    mov     %rax, %rdx
    imul    $56, %rdx
    add     -48(%rbp), %rdx
    add     $600, %rdx           # left[f]
    
    # Check for tiny values
    movsd   (%rcx), %xmm5        # rho_L
    movsd   (%rdx), %xmm6        # rho_R
    movsd   40(%rcx), %xmm7      # p_L
    movsd   40(%rdx), %xmm8      # p_R
    
    movsd   -8(%rbp), %xmm9      # tiny
    xorpd   %xmm10, %xmm10
    
    # Check if any tiny value condition is met
    movsd   %xmm5, %xmm11
    maxsd   %xmm10, %xmm11
    comisd  %xmm9, %xmm11
    jbe     .L_zero_flux
    comisd  %xmm11, %xmm5
    jbe     .L_zero_flux
    
    movsd   %xmm6, %xmm11
    maxsd   %xmm10, %xmm11
    comisd  %xmm9, %xmm11
    jbe     .L_zero_flux
    comisd  %xmm11, %xmm6
    jbe     .L_zero_flux
    
    movsd   %xmm7, %xmm11
    maxsd   %xmm10, %xmm11
    comisd  %xmm9, %xmm11
    jbe     .L_zero_flux
    comisd  %xmm11, %xmm7
    jbe     .L_zero_flux
    
    movsd   %xmm8, %xmm11
    maxsd   %xmm10, %xmm11
    comisd  %xmm9, %xmm11
    jbe     .L_zero_flux
    comisd  %xmm11, %xmm8
    jbe     .L_zero_flux
    
    # Compute Riemann flux
    call    .L_compute_riemann
    jmp     .L_add_viscosity
    
.L_zero_flux:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorpd   %xmm4, %xmm4
    
.L_add_viscosity:
    # Add artificial viscosity
    # Get cells f-1 and f from q
    mov     %r10, %rax
    sub     $1, %rax
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax           # Cell f-1
    
    mov     %r10, %rbx
    add     $4, %rbx
    imul    $56, %rbx
    add     %r13, %rbx           # Cell f
    
    # nu = cvisc * max(-(u_B - u_A), 0)
    movsd   8(%rax), %xmm5       # u_A
    movsd   8(%rbx), %xmm6       # u_B
    subsd   %xmm5, %xmm6
    negsd   %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6
    movsd   -32(%rbp), %xmm7     # cvisc
    mulsd   %xmm7, %xmm6
    movsd   %xmm6, -224(%rbp)    # nu
    
    # Build conserved variables C_A and C_B
    movsd   (%rax), %xmm5        # rho_A
    movsd   8(%rax), %xmm6       # u_A
    movsd   16(%rax), %xmm7      # v_A
    movsd   24(%rax), %xmm8      # w_A
    movsd   56(%rax), %xmm9      # re_A
    
    # E_A = 0.5*rho_A*(u_A^2 + v_A^2 + w_A^2) + re_A
    movsd   %xmm6, %xmm10
    mulsd   %xmm6, %xmm10        # u_A^2
    movsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11        # v_A^2
    addsd   %xmm11, %xmm10
    movsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm11        # w_A^2
    addsd   %xmm11, %xmm10
    movsd   .LC_05(%rip), %xmm11
    mulsd   %xmm5, %xmm10
    mulsd   %xmm11, %xmm10
    addsd   %xmm9, %xmm10        # E_A
    
    # C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E_A)
    movsd   %xmm5, -232(%rbp)    # C_A[0]
    movsd   %xmm6, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -240(%rbp)   # C_A[1]
    movsd   %xmm7, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -248(%rbp)   # C_A[2]
    movsd   %xmm8, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -256(%rbp)   # C_A[3]
    movsd   %xmm10, -264(%rbp)   # C_A[4]
    
    # Same for B
    movsd   (%rbx), %xmm5        # rho_B
    movsd   8(%rbx), %xmm6       # u_B
    movsd   16(%rbx), %xmm7      # v_B
    movsd   24(%rbx), %xmm8      # w_B
    movsd   56(%rbx), %xmm9      # re_B
    
    movsd   %xmm6, %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm10
    movsd   .LC_05(%rip), %xmm11
    mulsd   %xmm5, %xmm10
    mulsd   %xmm11, %xmm10
    addsd   %xmm9, %xmm10        # E_B
    
    movsd   %xmm5, -272(%rbp)    # C_B[0]
    movsd   %xmm6, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -280(%rbp)   # C_B[1]
    movsd   %xmm7, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -288(%rbp)   # C_B[2]
    movsd   %xmm8, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   %xmm11, -296(%rbp)   # C_B[3]
    movsd   %xmm10, -304(%rbp)   # C_B[4]
    
    # flux += nu*(C_A - C_B)
    movsd   -224(%rbp), %xmm5    # nu
    movsd   -232(%rbp), %xmm6
    subsd   -272(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm0
    
    movsd   -224(%rbp), %xmm5
    movsd   -240(%rbp), %xmm6
    subsd   -280(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm1
    
    movsd   -224(%rbp), %xmm5
    movsd   -248(%rbp), %xmm6
    subsd   -288(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm2
    
    movsd   -224(%rbp), %xmm5
    movsd   -256(%rbp), %xmm6
    subsd   -296(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3
    
    movsd   -224(%rbp), %xmm5
    movsd   -264(%rbp), %xmm6
    subsd   -304(%rbp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    
    # Store flux
    mov     %r10, %rax
    imul    $40, %rax
    add     %rbx, %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)
    
    inc     %r10
    jmp     .L_riemann_loop
    
.L_riemann_end:
    
    add     $1024, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.L_get_p:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   40(%rax), %xmm5
    ret

.L_get_gamma:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   48(%rax), %xmm6
    ret

.L_get_u:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   8(%rax), %xmm6
    ret

.L_get_var:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    mov     %r11, %rcx
    imul    $8, %rcx
    movsd   (%rax, %rcx), %xmm5
    ret

.L_compute_smoothness:
    movsd   -112(%rbp), %xmm0    # s0
    movsd   -120(%rbp), %xmm1    # s1
    movsd   -128(%rbp), %xmm2    # s2
    movsd   -136(%rbp), %xmm3    # s3
    movsd   -144(%rbp), %xmm4    # s4
    
    # b1 = (13/12)*(s0-2*s1+s2)^2 + (1/4)*(s0-4*s1+3*s2)^2
    movsd   %xmm0, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    
    movsd   %xmm0, %xmm6
    movsd   .LC_4(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .LC_3(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .LC_025(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -152(%rbp)
    
    # b2 = (13/12)*(s1-2*s2+s3)^2 + (1/4)*(s1-s3)^2
    movsd   %xmm1, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .LC_025(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -160(%rbp)
    
    # b3 = (13/12)*(s2-2*s3+s4)^2 + (1/4)*(3*s2-4*s3+s4)^2
    movsd   %xmm2, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    
    movsd   %xmm2, %xmm6
    movsd   .LC_3(%rip), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   .LC_4(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .LC_025(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -168(%rbp)
    
    ret

.L_weno_right:
    movsd   -112(%rbp), %xmm0    # s0
    movsd   -120(%rbp), %xmm1    # s1
    movsd   -128(%rbp), %xmm2    # s2
    movsd   -136(%rbp), %xmm3    # s3
    movsd   -144(%rbp), %xmm4    # s4
    
    # Right stencil with d = (0.1, 0.6, 0.3)
    movsd   -184(%rbp), %xmm5    # c1
    movsd   .LC_01(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -272(%rbp)    # a1
    
    movsd   -192(%rbp), %xmm5    # c2
    movsd   .LC_06(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -280(%rbp)    # a2
    
    movsd   -200(%rbp), %xmm5    # c3
    movsd   .LC_03(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -288(%rbp)    # a3
    
    movsd   -272(%rbp), %xmm5
    addsd   -280(%rbp), %xmm5
    addsd   -288(%rbp), %xmm5
    movsd   %xmm5, -296(%rbp)    # sum_a
    
    # w1 = a1/sum_a
    movsd   -272(%rbp), %xmm5
    divsd   -296(%rbp), %xmm5
    movsd   %xmm5, -304(%rbp)    # w1
    
    # w2 = a2/sum_a
    movsd   -280(%rbp), %xmm5
    divsd   -296(%rbp), %xmm5
    movsd   %xmm5, -312(%rbp)    # w2
    
    # w3 = a3/sum_a
    movsd   -288(%rbp), %xmm5
    divsd   -296(%rbp), %xmm5
    movsd   %xmm5, -320(%rbp)    # w3
    
    # p1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm0, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   .LC_7(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .LC_11(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -328(%rbp)
    
    # p2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   .LC_m1(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   .LC_5(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_2(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -336(%rbp)
    
    # p3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm2, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   .LC_5(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_m1(%rip), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -344(%rbp)
    
    # Result
    movsd   -304(%rbp), %xmm0
    mulsd   -328(%rbp), %xmm0
    movsd   -312(%rbp), %xmm1
    mulsd   -336(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -320(%rbp), %xmm1
    mulsd   -344(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    
    ret

.L_weno_left:
    movsd   -112(%rbp), %xmm0    # s0
    movsd   -120(%rbp), %xmm1    # s1
    movsd   -128(%rbp), %xmm2    # s2
    movsd   -136(%rbp), %xmm3    # s3
    movsd   -144(%rbp), %xmm4    # s4
    
    # Left stencil with d = (0.3, 0.6, 0.1)
    movsd   -184(%rbp), %xmm5    # c1
    movsd   .LC_03(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -272(%rbp)
    
    movsd   -192(%rbp), %xmm5    # c2
    movsd   .LC_06(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -280(%rbp)
    
    movsd   -200(%rbp), %xmm5    # c3
    movsd   .LC_01(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -288(%rbp)
    
    movsd   -272(%rbp), %xmm5
    addsd   -280(%rbp), %xmm5
    addsd   -288(%rbp), %xmm5
    movsd   %xmm5, -296(%rbp)
    
    # w1 = a1/sum_a
    movsd   -272(%rbp), %xmm5
    divsd   -296(%rbp), %xmm5
    movsd   %xmm5, -304(%rbp)
    
    # w2 = a2/sum_a
    movsd   -280(%rbp), %xmm5
    divsd   -296(%rbp), %xmm5
    movsd   %xmm5, -312(%rbp)
    
    # w3 = a3/sum_a
    movsd   -288(%rbp), %xmm5
    divsd   -296(%rbp), %xmm5
    movsd   %xmm5, -320(%rbp)
    
    # p1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   .LC_m1(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .LC_5(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LC_6(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -328(%rbp)
    
    # p2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm1, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   .LC_5(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_m1(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -336(%rbp)
    
    # p3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   %xmm2, %xmm5
    movsd   .LC_11(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   .LC_7(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .LC_2(%rip), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .LC_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, -344(%rbp)
    
    # Result
    movsd   -304(%rbp), %xmm0
    mulsd   -328(%rbp), %xmm0
    movsd   -312(%rbp), %xmm1
    mulsd   -336(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -320(%rbp), %xmm1
    mulsd   -344(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    
    ret

.L_compute_riemann:
    # Get states
    mov     %r10, %rax
    sub     $1, %rax
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax           # Cell f-1 in q
    
    mov     %r10, %rbx
    add     $4, %rbx
    imul    $56, %rbx
    add     %r13, %rbx           # Cell f in q
    
    movsd   (%rax), %xmm5        # rho_L
    movsd   8(%rax), %xmm6       # u_L
    movsd   16(%rax), %xmm7      # v_L
    movsd   24(%rax), %xmm8      # w_L
    movsd   40(%rax), %xmm9      # p_L
    movsd   48(%rax), %xmm10     # gamma_L
    movsd   56(%rax), %xmm11     # re_L
    
    movsd   %xmm5, -312(%rbp)
    movsd   %xmm6, -320(%rbp)
    movsd   %xmm7, -328(%rbp)
    movsd   %xmm8, -336(%rbp)
    movsd   %xmm9, -344(%rbp)
    movsd   %xmm10, -352(%rbp)
    movsd   %xmm11, -360(%rbp)
    
    movsd   (%rbx), %xmm5        # rho_R
    movsd   8(%rbx), %xmm6       # u_R
    movsd   16(%rbx), %xmm7      # v_R
    movsd   24(%rbx), %xmm8      # w_R
    movsd   40(%rbx), %xmm9      # p_R
    movsd   48(%rbx), %xmm10     # gamma_R
    movsd   56(%rbx), %xmm11     # re_R
    
    movsd   %xmm5, -368(%rbp)
    movsd   %xmm6, -376(%rbp)
    movsd   %xmm7, -384(%rbp)
    movsd   %xmm8, -392(%rbp)
    movsd   %xmm9, -400(%rbp)
    movsd   %xmm10, -408(%rbp)
    movsd   %xmm11, -416(%rbp)
    
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   -352(%rbp), %xmm0
    mulsd   -344(%rbp), %xmm0
    divsd   -312(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -424(%rbp)    # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   -408(%rbp), %xmm0
    mulsd   -400(%rbp), %xmm0
    divsd   -368(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -432(%rbp)    # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd   -320(%rbp), %xmm0
    subsd   -424(%rbp), %xmm0
    movsd   -376(%rbp), %xmm1
    subsd   -432(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -440(%rbp)    # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd   -320(%rbp), %xmm0
    addsd   -424(%rbp), %xmm0
    movsd   -376(%rbp), %xmm1
    addsd   -432(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -448(%rbp)    # SR
    
    # Compute conserved variables U_L, U_R
    # U_K = (rho_K, rho_K*u_K, rho_K*v_K, rho_K*w_K, E_K)
    movsd   -312(%rbp), %xmm5    # rho_L
    movsd   -320(%rbp), %xmm6    # u_L
    movsd   -328(%rbp), %xmm7    # v_L
    movsd   -336(%rbp), %xmm8    # w_L
    movsd   -360(%rbp), %xmm11   # re_L
    
    # E_L = 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
    movsd   %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    movsd   %xmm7, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    movsd   .LC_05(%rip), %xmm10
    mulsd   %xmm5, %xmm9
    mulsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9        # E_L
    
    movsd   %xmm5, -456(%rbp)    # U_L[0]
    movsd   %xmm6, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, -464(%rbp)   # U_L[1]
    movsd   %xmm7, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, -472(%rbp)   # U_L[2]
    movsd   %xmm8, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, -480(%rbp)   # U_L[3]
    movsd   %xmm9, -488(%rbp)    # U_L[4]
    
    # Same for R
    movsd   -368(%rbp), %xmm5    # rho_R
    movsd   -376(%rbp), %xmm6    # u_R
    movsd   -384(%rbp), %xmm7    # v_R
    movsd   -392(%rbp), %xmm8    # w_R
    movsd   -416(%rbp), %xmm11   # re_R
    
    movsd   %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    movsd   %xmm7, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    movsd   .LC_05(%rip), %xmm10
    mulsd   %xmm5, %xmm9
    mulsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9        # E_R
    
    movsd   %xmm5, -496(%rbp)    # U_R[0]
    movsd   %xmm6, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, -504(%rbp)   # U_R[1]
    movsd   %xmm7, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, -512(%rbp)   # U_R[2]
    movsd   %xmm8, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, -520(%rbp)   # U_R[3]
    movsd   %xmm9, -528(%rbp)    # U_R[4]
    
    # Compute fluxes F_K = (rho_K*u_K, rho_K*u_K*u_K + p_K, rho_K*u_K*v_K, rho_K*u_K*w_K, (E_K + p_K)*u_K)
    movsd   -312(%rbp), %xmm5    # rho_L
    movsd   -320(%rbp), %xmm6    # u_L
    movsd   -328(%rbp), %xmm7    # v_L
    movsd   -336(%rbp), %xmm8    # w_L
    movsd   -344(%rbp), %xmm9    # p_L
    movsd   -488(%rbp), %xmm10   # E_L
    
    movsd   %xmm5, %xmm11
    mulsd   %xmm6, %xmm11        # rho_L*u_L
    movsd   %xmm11, -536(%rbp)   # F_L[0]
    
    movsd   %xmm11, %xmm12
    mulsd   %xmm6, %xmm12
    addsd   %xmm9, %xmm12        # rho_L*u_L*u_L + p_L
    movsd   %xmm12, -544(%rbp)   # F_L[1]
    
    movsd   %xmm11, %xmm12
    mulsd   %xmm7, %xmm12        # rho_L*u_L*v_L
    movsd   %xmm12, -552(%rbp)   # F_L[2]
    
    movsd   %xmm11, %xmm12
    mulsd   %xmm8, %xmm12        # rho_L*u_L*w_L
    movsd   %xmm12, -560(%rbp)   # F_L[3]
    
    movsd   %xmm10, %xmm12
    addsd   %xmm9, %xmm12
    mulsd   %xmm6, %xmm12        # (E_L + p_L)*u_L
    movsd   %xmm12, -568(%rbp)   # F_L[4]
    
    # Same for R
    movsd   -368(%rbp), %xmm5    # rho_R
    movsd   -376(%rbp), %xmm6    # u_R
    movsd   -384(%rbp), %xmm7    # v_R
    movsd   -392(%rbp), %xmm8    # w_R
    movsd   -400(%rbp), %xmm9    # p_R
    movsd   -528(%rbp), %xmm10   # E_R
    
    movsd   %xmm5, %xmm11
    mulsd   %xmm6, %xmm11        # rho_R*u_R
    movsd   %xmm11, -576(%rbp)   # F_R[0]
    
    movsd   %xmm11, %xmm12
    mulsd   %xmm6, %xmm12
    addsd   %xmm9, %xmm12        # rho_R*u_R*u_R + p_R
    movsd   %xmm12, -584(%rbp)   # F_R[1]
    
    movsd   %xmm11, %xmm12
    mulsd   %xmm7, %xmm12        # rho_R*u_R*v_R
    movsd   %xmm12, -592(%rbp)   # F_R[2]
    
    movsd   %xmm11, %xmm12
    mulsd   %xmm8, %xmm12        # rho_R*u_R*w_R
    movsd   %xmm12, -600(%rbp)   # F_R[3]
    
    movsd   %xmm10, %xmm12
    addsd   %xmm9, %xmm12
    mulsd   %xmm6, %xmm12        # (E_R + p_R)*u_R
    movsd   %xmm12, -608(%rbp)   # F_R[4]
    
    # Check hybrid and shock
    movsd   -440(%rbp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    
    comisd  %xmm1, %xmm0
    jbe     .L_riemann_not_SLpos
    
    # Use F_L
    movsd   -536(%rbp), %xmm0
    movsd   -544(%rbp), %xmm1
    movsd   -552(%rbp), %xmm2
    movsd   -560(%rbp), %xmm3
    movsd   -568(%rbp), %xmm4
    ret
    
.L_riemann_not_SLpos:
    movsd   -448(%rbp), %xmm0    # SR
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jge     .L_riemann_hll
    
    # Use F_R
    movsd   -576(%rbp), %xmm0
    movsd   -584(%rbp), %xmm1
    movsd   -592(%rbp), %xmm2
    movsd   -600(%rbp), %xmm3
    movsd   -608(%rbp), %xmm4
    ret
    
.L_riemann_hll:
    # HLL flux
    movsd   -440(%rbp), %xmm5    # SL
    movsd   -448(%rbp), %xmm6    # SR
    
    # Compute (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7         # SR - SL
    
    # Component 0 (mass)
    movsd   -536(%rbp), %xmm0    # F_L[0]
    mulsd   %xmm6, %xmm0
    movsd   -576(%rbp), %xmm8    # F_R[0]
    mulsd   %xmm5, %xmm8
    subsd   %xmm8, %xmm0
    movsd   -496(%rbp), %xmm8    # U_R[0]
    subsd   -456(%rbp), %xmm8    # U_R[0] - U_L[0]
    movsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm0
    divsd   %xmm7, %xmm0
    
    # Component 1 (x-momentum)
    movsd   -544(%rbp), %xmm1    # F_L[1]
    mulsd   %xmm6, %xmm1
    movsd   -584(%rbp), %xmm8    # F_R[1]
    mulsd   %xmm5, %xmm8
    subsd   %xmm8, %xmm1
    movsd   -504(%rbp), %xmm8    # U_R[1] - U_L[1]
    subsd   -464(%rbp), %xmm8
    movsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm1
    divsd   %xmm7, %xmm1
    
    # Component 2 (y-momentum)
    movsd   -552(%rbp), %xmm2    # F_L[2]
    mulsd   %xmm6, %xmm2
    movsd   -592(%rbp), %xmm8    # F_R[2]
    mulsd   %xmm5, %xmm8
    subsd   %xmm8, %xmm2
    movsd   -512(%rbp), %xmm8    # U_R[2] - U_L[2]
    subsd   -472(%rbp), %xmm8
    movsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm2
    divsd   %xmm7, %xmm2
    
    # Component 3 (z-momentum)
    movsd   -560(%rbp), %xmm3    # F_L[3]
    mulsd   %xmm6, %xmm3
    movsd   -600(%rbp), %xmm8    # F_R[3]
    mulsd   %xmm5, %xmm8
    subsd   %xmm8, %xmm3
    movsd   -520(%rbp), %xmm8    # U_R[3] - U_L[3]
    subsd   -480(%rbp), %xmm8
    movsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm3
    divsd   %xmm7, %xmm3
    
    # Component 4 (energy)
    movsd   -568(%rbp), %xmm4    # F_L[4]
    mulsd   %xmm6, %xmm4
    movsd   -608(%rbp), %xmm8    # F_R[4]
    mulsd   %xmm5, %xmm8
    subsd   %xmm8, %xmm4
    movsd   -528(%rbp), %xmm8    # U_R[4] - U_L[4]
    subsd   -488(%rbp), %xmm8
    movsd   %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm4
    divsd   %xmm7, %xmm4
    
    ret

.data
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
.LC_01:         .double 0.1
.LC_025:        .double 0.25
.LC_03:         .double 0.3
.LC_05:         .double 0.5
.LC_06:         .double 0.6
.LC_075:        .double 0.75
.LC_085:        .double 0.85
.LC_1e99:       .double 1.0e-99
.LC_1e36:       .double 1.0e-36
.LC_2:          .double 2.0
.LC_3:          .double 3.0
.LC_4:          .double 4.0
.LC_5:          .double 5.0
.LC_6:          .double 6.0
.LC_7:          .double 7.0
.LC_11:         .double 11.0
.LC_13_12:      .double 1.08333333333
.LC_m1:         .double -1.0
.LC_absmask:    .quad 0x7fffffffffffffff
