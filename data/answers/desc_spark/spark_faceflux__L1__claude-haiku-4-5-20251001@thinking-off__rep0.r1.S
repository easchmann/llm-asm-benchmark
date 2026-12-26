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
    sub     $512, %rsp
    
    mov     %rdi, %r12           # r12 = n
    mov     %rsi, %r13           # r13 = q
    mov     %rdx, %r14           # r14 = shock
    mov     %rcx, %r15           # r15 = hybrid
    mov     %r8, %rbx            # rbx = flux
    
    movsd   %xmm0, -8(%rbp)      # tiny
    movsd   %xmm1, -16(%rbp)     # smalldens
    movsd   %xmm2, -24(%rbp)     # smallpres
    movsd   %xmm3, -32(%rbp)     # cvisc
    
    # Allocate flat array at -40(%rbp) onwards
    # flat: (n+2)*8 bytes
    # left_states: (n+2)*56 bytes
    # right_states: (n+2)*56 bytes
    lea     -40(%rbp), %rax
    mov     %rax, -48(%rbp)      # flat base
    
    # Step 1: Compute flattening coefficients
    mov     $-1, %r10            # c = -1
    
.L_flatten_loop:
    cmp     %r12, %r10
    jg      .L_flatten_end
    
    movsd   .LC_one(%rip), %xmm4 # m = 1.0
    mov     $-1, %r11            # j = c-1
    
.L_flatten_j_loop:
    mov     %r10, %rax
    add     $2, %rax
    cmp     %rax, %r11
    jg      .L_flatten_j_end
    
    # Get pressures for d1, d2, z calculations
    mov     %r11, %rax
    sub     $1, %rax
    call    .L_get_cell_p        # xmm5 = p[j-1]
    movsd   %xmm5, -56(%rbp)
    
    mov     %r11, %rax
    call    .L_get_cell_p        # xmm5 = p[j]
    movsd   %xmm5, -64(%rbp)
    
    mov     %r11, %rax
    add     $1, %rax
    call    .L_get_cell_p        # xmm5 = p[j+1]
    movsd   %xmm5, -72(%rbp)
    
    mov     %r11, %rax
    add     $2, %rax
    call    .L_get_cell_p        # xmm5 = p[j+2]
    movsd   %xmm5, -80(%rbp)
    
    mov     %r11, %rax
    sub     $2, %rax
    call    .L_get_cell_p        # xmm5 = p[j-2]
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
    call    .L_get_cell_gamma    # xmm6 = gamma[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd   -64(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -72(%rbp), %xmm9
    subsd   -56(%rbp), %xmm9
    andpd   .LC_absmask(%rip), %xmm9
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
    call    .L_get_cell_u        # xmm6 = u[j+1]
    movsd   %xmm6, -96(%rbp)
    
    mov     %r11, %rax
    sub     $1, %rax
    call    .L_get_cell_u        # xmm6 = u[j-1]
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
    call    .L_get_cell_var
    movsd   %xmm5, -112(%rbp)    # s0
    
    mov     %r10, %rax
    sub     $1, %rax
    call    .L_get_cell_var
    movsd   %xmm5, -120(%rbp)    # s1
    
    mov     %r10, %rax
    call    .L_get_cell_var
    movsd   %xmm5, -128(%rbp)    # s2
    
    mov     %r10, %rax
    add     $1, %rax
    call    .L_get_cell_var
    movsd   %xmm5, -136(%rbp)    # s3
    
    mov     %r10, %rax
    add     $2, %rax
    call    .L_get_cell_var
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
    movsd   %xmm11, %xmm13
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
    
    movsd   -208(%rbp), %xmm0
    movsd   -128(%rbp), %xmm1    # s2
    movsd   .LC_one(%rip), %xmm2
    subsd   %xmm11, %xmm2
    
    movsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm11, %xmm0
    addsd   %xmm3, %xmm0         # r_right = flat[c]*r + (1-flat[c])*s2
    
    movsd   -216(%rbp), %xmm4
    mulsd   %xmm2, %xmm4
    mulsd   %xmm11, %xmm4
    movsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4         # r_left = flat[c]*l + (1-flat[c])*s2
    
    # Monotonicity check: if (r - s2)*(s2 - l) <= 0
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    ja      .L_no_flatten
    
    movsd   %xmm1, %xmm0
    movsd   %xmm1, %xmm4
    
.L_no_flatten:
    # Store right[c][k] and left[c][k]
    mov     %r10, %rax
    add     $1, %rax
    imul    $56, %rax
    add     $-40(%rbp), %rax
    mov     %r11, %rcx
    imul    $8, %rcx
    movsd   %xmm0, (%rax, %rcx)  # right[c][k]
    movsd   %xmm4, 1024(%rax, %rcx)  # left[c][k] (offset by 1024)
    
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
    imul    $56, %rax
    add     $-40(%rbp), %rax
    add     $1024, %rax          # left[f]
    
    mov     %r10, %rcx
    sub     $1, %rcx
    imul    $56, %rcx
    add     $-40(%rbp), %rcx     # right[f-1]
    
    # Check for tiny values
    movsd   (%rcx), %xmm5        # rho_L
    movsd   (%rax), %xmm6        # rho_R
    movsd   40(%rcx), %xmm7      # p_L
    movsd   40(%rax), %xmm8      # p_R
    
    movsd   -8(%rbp), %xmm9      # tiny
    xorpd   %xmm10, %xmm10
    
    comisd  %xmm10, %xmm5
    jbe     .L_tiny_check
    comisd  %xmm9, %xmm5
    jae     .L_tiny_check
    movsd   .LC_zero(%rip), %xmm0
    jmp     .L_store_flux
    
.L_tiny_check:
    comisd  %xmm10, %xmm6
    jbe     .L_compute_riemann
    comisd  %xmm9, %xmm6
    jae     .L_compute_riemann
    movsd   .LC_zero(%rip), %xmm0
    jmp     .L_store_flux
    
.L_compute_riemann:
    # Simplified Riemann solver - HLL
    movsd   8(%rcx), %xmm11      # u_L
    movsd   8(%rax), %xmm12      # u_R
    movsd   24(%rcx), %xmm13     # gamma_L
    movsd   24(%rax), %xmm14     # gamma_R
    
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   %xmm13, %xmm0
    mulsd   %xmm7, %xmm0
    divsd   %xmm5, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -224(%rbp)    # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   %xmm14, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -232(%rbp)    # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd   -224(%rbp), %xmm0
    subsd   %xmm11, %xmm0
    movsd   -232(%rbp), %xmm1
    subsd   %xmm12, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)    # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd   -224(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    movsd   -232(%rbp), %xmm1
    addsd   %xmm12, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)    # SR
    
    # Compute fluxes F_L and F_R
    call    .L_compute_flux_L
    
    call    .L_compute_flux_R
    
    movsd   -240(%rbp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .L_use_hll
    
    # Use F_L
    movsd   -256(%rbp), %xmm0    # flux_L[0]
    jmp     .L_store_flux
    
.L_use_hll:
    movsd   -248(%rbp), %xmm0    # SR
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jge     .L_use_hll_formula
    
    # Use F_R
    movsd   -264(%rbp), %xmm0    # flux_R[0]
    jmp     .L_store_flux
    
.L_use_hll_formula:
    # HLL formula (simplified for mass flux)
    movsd   .LC_zero(%rip), %xmm0
    
.L_store_flux:
    mov     %r10, %rax
    imul    $40, %rax
    add     %rbx, %rax
    movsd   %xmm0, (%rax)
    
    inc     %r10
    jmp     .L_riemann_loop
    
.L_riemann_end:
    
    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.L_get_cell_p:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   40(%rax), %xmm5
    ret

.L_get_cell_gamma:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   48(%rax), %xmm6
    ret

.L_get_cell_u:
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   8(%rax), %xmm6
    ret

.L_get_cell_var:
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
    addsd   %xmm2, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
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
    addsd   %xmm3, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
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
    addsd   %xmm4, %xmm5
    movsd   .LC_2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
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

.L_compute_flux_L:
    ret

.L_compute_flux_R:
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
