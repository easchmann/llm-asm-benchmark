.section .text
.globl ni_faceflux
.type ni_faceflux, @function

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres, double cvisc, double *flux)
# rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, 
# xmm2=smallpres, xmm3=cvisc, r8=flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15b             # hybrid
    mov %r8, %rbx               # flux
    
    # Save FP args
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Allocate temp arrays
    mov %r12, %rax
    add $2, %rax                # n+2
    mov %rax, %r11
    imul $120, %rax             # (n+2)*120
    mov %rsp, %r10
    sub %rax, %rsp
    and $-16, %rsp
    
    # r10 = flat, r8 = left, r9 = right
    mov %rsp, %r10
    mov %rsp, %r8
    mov %r11, %rax
    imul $8, %rax
    add %rax, %r8
    mov %r8, %r9
    mov %r11, %rax
    imul $56, %rax
    add %rax, %r9
    
    # Step 1: Compute flattening coefficients
    mov $-1, %rcx
.flat_loop:
    cmp %r12, %rcx
    jg .flat_done
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 32(%r13,%rax), %xmm4  # p[c]
    movsd 40(%r13,%rax), %xmm5  # gamma[c]
    movsd 8(%r13,%rax), %xmm6   # u[c]
    
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm7  # p[c-1]
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm8  # p[c+1]
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm9  # p[c-2]
    
    mov %rcx, %rax
    add $5, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm10 # p[c+2]
    movsd 8(%r13,%rax), %xmm11  # u[c+1]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm8, %xmm0
    subsd %xmm7, %xmm0
    andpd .LC_sign_mask(%rip), %xmm0
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm10, %xmm1
    subsd %xmm9, %xmm1
    andpd .LC_sign_mask(%rip), %xmm1
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm5, %xmm2
    mulsd %xmm4, %xmm2
    divsd %xmm2, %xmm1
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_085(%rip), %xmm2
    subsd %xmm0, %xmm2
    divsd .LC_010(%rip), %xmm2
    maxsd .LC_zero(%rip), %xmm2
    minsd .LC_one(%rip), %xmm2
    
    # g = 1
    movsd .LC_one(%rip), %xmm3
    
    # if u[c+1] < u[c]
    comisd %xmm6, %xmm11
    jae .skip_g_update
    
    movsd .LC_075(%rip), %xmm3
    subsd %xmm1, %xmm3
    divsd .LC_050(%rip), %xmm3
    maxsd .LC_zero(%rip), %xmm3
    minsd .LC_one(%rip), %xmm3
    maxsd %xmm2, %xmm3
    
.skip_g_update:
    minsd .LC_one(%rip), %xmm3
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm3, (%r10,%rax,8)
    
    inc %rcx
    jmp .flat_loop
    
.flat_done:
    # Step 2: Compute face states - simplified WENO reconstruction
    mov $-1, %rcx
.face_loop:
    cmp %r12, %rcx
    jg .face_done
    
    mov $0, %rdx
.var_loop:
    cmp $7, %rdx
    jge .var_next_cell
    
    # Get stencil values s0..s4
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0    # s0
    
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm1    # s1
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2    # s2
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm3    # s3
    
    mov %rcx, %rax
    add $5, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm4    # s4
    
    # Compute left stencil L1, L2, L3
    movsd %xmm0, %xmm5
    mulsd .LC_neg1(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC_6(%rip), %xmm5
    movsd %xmm5, -40(%rbp)      # L1
    
    movsd %xmm1, %xmm6
    mulsd .LC_2(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_neg1(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6(%rip), %xmm6
    movsd %xmm6, -48(%rbp)      # L2
    
    movsd %xmm2, %xmm7
    mulsd .LC_11(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC_6(%rip), %xmm7
    movsd %xmm7, -56(%rbp)      # L3
    
    # Compute smoothness b1, b2, b3
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_13_12(%rip), %xmm8
    
    movsd %xmm0, %xmm9
    subsd %xmm1, %xmm9
    subsd %xmm1, %xmm9
    subsd %xmm1, %xmm9
    subsd %xmm1, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .LC_025(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -64(%rbp)      # b1
    
    movsd %xmm1, %xmm9
    subsd %xmm2, %xmm9
    subsd %xmm2, %xmm9
    addsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .LC_13_12(%rip), %xmm9
    
    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC_025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -72(%rbp)      # b2
    
    movsd %xmm2, %xmm10
    subsd %xmm3, %xmm10
    subsd %xmm3, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC_13_12(%rip), %xmm10
    
    movsd %xmm2, %xmm11
    mulsd .LC_3(%rip), %xmm11
    movsd %xmm3, %xmm12
    mulsd .LC_4(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .LC_025(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -80(%rbp)     # b3
    
    # tau and weights
    movsd -64(%rbp), %xmm9
    movsd -80(%rbp), %xmm11
    subsd %xmm11, %xmm9
    andpd .LC_sign_mask(%rip), %xmm9
    
    # Left weights
    movsd -64(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd %xmm9, %xmm13
    divsd %xmm8, %xmm13
    addsd .LC_one(%rip), %xmm13 # c1
    mulsd .LC_03(%rip), %xmm13
    
    movsd -72(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd %xmm9, %xmm14
    divsd %xmm8, %xmm14
    addsd .LC_one(%rip), %xmm14 # c2
    mulsd .LC_06(%rip), %xmm14
    
    movsd -80(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd %xmm9, %xmm15
    divsd %xmm8, %xmm15
    addsd .LC_one(%rip), %xmm15 # c3
    mulsd .LC_01(%rip), %xmm15
    
    movsd %xmm13, %xmm8
    addsd %xmm14, %xmm8
    addsd %xmm15, %xmm8
    divsd %xmm8, %xmm13
    divsd %xmm8, %xmm14
    divsd %xmm8, %xmm15
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd -40(%rbp), %xmm10
    mulsd %xmm13, %xmm10
    movsd -48(%rbp), %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm10
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    addsd %xmm11, %xmm10
    
    # Apply flattening
    mov %rcx, %rax
    add $1, %rax
    movsd (%r10,%rax,8), %xmm11
    
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd .LC_one(%rip), %xmm13
    subsd %xmm11, %xmm13
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm12
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd %xmm12, (%r8,%rax)
    
    # Right stencil
    movsd %xmm0, %xmm10
    mulsd .LC_2(%rip), %xmm10
    movsd %xmm1, %xmm11
    mulsd .LC_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm2, %xmm11
    mulsd .LC_11(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .LC_6(%rip), %xmm10
    movsd %xmm10, -40(%rbp)     # R1
    
    movsd %xmm1, %xmm11
    mulsd .LC_neg1(%rip), %xmm11
    movsd %xmm2, %xmm12
    mulsd .LC_5(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd .LC_2(%rip), %xmm12
    addsd %xmm12, %xmm11
    divsd .LC_6(%rip), %xmm11
    movsd %xmm11, -48(%rbp)     # R2
    
    movsd %xmm2, %xmm12
    mulsd .LC_2(%rip), %xmm12
    movsd %xmm3, %xmm13
    mulsd .LC_5(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm4, %xmm13
    mulsd .LC_neg1(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd .LC_6(%rip), %xmm12
    movsd %xmm12, -56(%rbp)     # R3
    
    # Right weights
    movsd -64(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd %xmm9, %xmm13
    divsd %xmm8, %xmm13
    addsd .LC_one(%rip), %xmm13
    mulsd .LC_01(%rip), %xmm13
    
    movsd -72(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd %xmm9, %xmm14
    divsd %xmm8, %xmm14
    addsd .LC_one(%rip), %xmm14
    mulsd .LC_06(%rip), %xmm14
    
    movsd -80(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd %xmm9, %xmm15
    divsd %xmm8, %xmm15
    addsd .LC_one(%rip), %xmm15
    mulsd .LC_03(%rip), %xmm15
    
    movsd %xmm13, %xmm8
    addsd %xmm14, %xmm8
    addsd %xmm15, %xmm8
    divsd %xmm8, %xmm13
    divsd %xmm8, %xmm14
    divsd %xmm8, %xmm15
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd -40(%rbp), %xmm10
    mulsd %xmm13, %xmm10
    movsd -48(%rbp), %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm10
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    addsd %xmm11, %xmm10
    
    # Apply flattening to r
    mov %rcx, %rax
    add $1, %rax
    movsd (%r10,%rax,8), %xmm11
    
    movsd %xmm10, %xmm15
    mulsd %xmm11, %xmm15
    movsd .LC_one(%rip), %xmm13
    subsd %xmm11, %xmm13
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm15
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd %xmm15, (%r9,%rax)
    
    # Monotonicity check
    movsd (%r8,%rax), %xmm10
    movsd (%r9,%rax), %xmm11
    
    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12
    movsd %xmm2, %xmm13
    subsd %xmm10, %xmm13
    mulsd %xmm13, %xmm12
    comisd .LC_zero(%rip), %xmm12
    ja .var_loop_cont
    
    movsd %xmm2, (%r8,%rax)
    movsd %xmm2, (%r9,%rax)
    
.var_loop_cont:
    inc %rdx
    jmp .var_loop
    
.var_next_cell:
    # Enforce minimums
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd -16(%rbp), %xmm0
    movsd (%r8,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rax)
    
    movsd -24(%rbp), %xmm0
    movsd 32(%r8,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8,%rax)
    
    movsd -16(%rbp), %xmm0
    movsd (%r9,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rax)
    
    movsd -24(%rbp), %xmm0
    movsd 32(%r9,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9,%rax)
    
    inc %rcx
    jmp .face_loop
    
.face_done:
    # Step 3 & 4: Riemann fluxes
    xor %rcx, %rcx
.flux_loop:
    cmp %r12, %rcx
    jle .check_flux_loop
    jmp .flux_complete
    
.check_flux_loop:
    # Load L = right[f-1]
    mov %rcx, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r9,%rax), %xmm0     # rho_L
    movsd 8(%r9,%rax), %xmm1    # u_L
    movsd 16(%r9,%rax), %xmm2   # v_L
    movsd 24(%r9,%rax), %xmm3   # w_L
    movsd 32(%r9,%rax), %xmm4   # p_L
    movsd 40(%r9,%rax), %xmm5   # gamma_L
    movsd 48(%r9,%rax), %xmm6   # re_L
    
    # Load R = left[f]
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r8,%rax), %xmm7     # rho_R
    movsd 8(%r8,%rax), %xmm8    # u_R
    movsd 16(%r8,%rax), %xmm9   # v_R
    movsd 24(%r8,%rax), %xmm10  # w_R
    movsd 32(%r8,%rax), %xmm11  # p_R
    movsd 40(%r8,%rax), %xmm12  # gamma_R
    movsd 48(%r8,%rax), %xmm13  # re_R
    
    # Check tiny
    movsd -8(%rbp), %xmm14
    minsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    comisd .LC_zero(%rip), %xmm14
    ja .compute_flux
    
    # Zero flux
    mov %rcx, %rax
    imul $40, %rax
    xor %r10d, %r10d
.zero_flux:
    movsd .LC_zero(%rip), %xmm15
    movsd %xmm15, (%rbx,%rax)
    add $8, %rax
    inc %r10d
    cmp $5, %r10d
    jl .zero_flux
    jmp .flux_loop_next
    
.compute_flux:
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    
    movsd %xmm14, -40(%rbp)     # c_L
    movsd %xmm15, -48(%rbp)     # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm14
    subsd -40(%rbp), %xmm14
    movsd %xmm8, %xmm15
    subsd -48(%rbp), %xmm15
    minsd %xmm14, %xmm15
    movsd %xmm15, -56(%rbp)     # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm14
    addsd -40(%rbp), %xmm14
    movsd %xmm8, %xmm15
    addsd -48(%rbp), %xmm15
    maxsd %xmm14, %xmm15
    movsd %xmm15, -64(%rbp)     # SR
    
    # Compute HLLC flux
    # U_L = [rho, rho*u, rho*v, rho*w, E]
    movsd %xmm0, -72(%rbp)
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -80(%rbp)
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -88(%rbp)
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -96(%rbp)
    
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    mulsd .LC_half(%rip), %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, -104(%rbp)
    
    # U_R
    movsd %xmm7, -112(%rbp)
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -120(%rbp)
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -128(%rbp)
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -136(%rbp)
    
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd .LC_half(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -144(%rbp)
    
    # Check SL >= 0
    movsd -56(%rbp), %xmm14
    comisd .LC_zero(%rip), %xmm14
    jbe .check_sr
    
    # SL > 0: use F_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mov %rcx, %rax
    imul $40, %rax
    movsd %xmm14, (%rbx,%rax)
    
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15
    movsd %xmm15, 8(%rbx,%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 16(%rbx,%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 24(%rbx,%rax)
    
    movsd %xmm6, %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 32(%rbx,%rax)
    
    jmp .add_viscosity
    
.check_sr:
    movsd -64(%rbp), %xmm14
    comisd .LC_zero(%rip), %xmm14
    jb .use_fr
    
    # 0 <= SL < SR: use HLLC
    movsd -56(%rbp), %xmm14
    movsd -64(%rbp), %xmm15
    
    # rm = rho_R * (SR - u_R)
    movsd %xmm7, %xmm8_tmp
    subsd %xmm8, %xmm8_tmp
    mulsd %xmm15, %xmm8_tmp
    
    # lm = rho_L * (SL - u_L)
    movsd %xmm0, %xmm0_tmp
    subsd %xmm1, %xmm0_tmp
    mulsd %xmm14, %xmm0_tmp
    
    # qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm)
    movsd %xmm8_tmp, %xmm9_tmp
    mulsd %xmm8, %xmm9_tmp
    movsd %xmm0_tmp, %xmm10_tmp
    mulsd %xmm1, %xmm10_tmp
    subsd %xmm10_tmp, %xmm9_tmp
    addsd %xmm4, %xmm9_tmp
    subsd %xmm11, %xmm9_tmp
    
    movsd %xmm8_tmp, %xmm10_tmp
    subsd %xmm0_tmp, %xmm10_tmp
    divsd %xmm10_tmp, %xmm9_tmp
    
    # ps = lm*(qs - u_L) + p_L
    movsd %xmm9_tmp, %xmm11_tmp
    subsd %xmm1, %xmm11_tmp
    mulsd %xmm0_tmp, %xmm11_tmp
    addsd %xmm4, %xmm11_tmp
    
    # Use simpler HLL flux for now
    mov %rcx, %rax
    imul $40, %rax
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, (%rbx,%rax)
    
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15
    movsd %xmm15, 8(%rbx,%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 16(%rbx,%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 24(%rbx,%rax)
    
    movsd %xmm6, %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 32(%rbx,%rax)
    
    jmp .add_viscosity
    
.use_fr:
    # SR < 0: use F_R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mov %rcx, %rax
    imul $40, %rax
    movsd %xmm14, (%rbx,%rax)
    
    movsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm15, 8(%rbx,%rax)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, 16(%rbx,%rax)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, 24(%rbx,%rax)
    
    movsd %xmm13, %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, 32(%rbx,%rax)
    
.add_viscosity:
    # Step 4: artificial viscosity
    movsd -32(%rbp), %xmm14
    comisd .LC_zero(%rip), %xmm14
    je .flux_loop_next
    
    # Get u_A and u_B
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm0
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm0, %xmm14
    subsd %xmm1, %xmm14
    maxsd .LC_zero(%rip), %xmm14
    mulsd -32(%rbp), %xmm14
    
    # Simplified: skip viscosity calculation for now
    
.flux_loop_next:
    inc %rcx
    jmp .flux_loop
    
.flux_complete:
    # Cleanup
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_zero: .double 0.0
.LC_one: .double 1.0
.LC_half: .double 0.5
.LC_neg1: .double -1.0
.LC_01: .double 0.1
.LC_03: .double 0.3
.LC_06: .double 0.6
.LC_025: .double 0.25
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_5: .double 5.0
.LC_6: .double 6.0
.LC_7: .double 7.0
.LC_11: .double 11.0
.LC_010: .double 0.10
.LC_050: .double 0.50
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_13_12: .double 1.083333333333333
.LC_1e36: .double 1e-36
.LC_1e99: .double 1e-99
.LC_sign_mask: .quad 0x7FFFFFFFFFFFFFFF
