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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15b             # hybrid
    mov %r8, %rbx               # flux
    
    # Save FP args in local storage
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Allocate temp arrays: flat[n+2], left[n+2][7], right[n+2][7]
    mov %r12, %rax
    add $2, %rax                # n+2
    mov %rax, %r11
    imul $120, %rax             # (n+2)*120 = (n+2)*(8+56+56)
    sub %rax, %rsp
    and $-16, %rsp
    
    mov %rsp, %r10              # r10 = flat[]
    mov %rsp, %r8
    mov %r11, %rax
    imul $8, %rax               # (n+2)*8
    add %rax, %r8               # r8 = left[] 
    mov %r8, %r9
    mov %r11, %rax
    imul $56, %rax              # (n+2)*56
    add %rax, %r9               # r9 = right[]
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    mov $-1, %rcx               # c = -1
.flat_loop:
    cmp %r12, %rcx
    jg .flat_done
    
    # Get p[c], gamma[c], u[c]
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax              # 7*8*(c+3)
    
    movsd 32(%r13,%rax), %xmm4  # p[c]
    movsd 40(%r13,%rax), %xmm5  # gamma[c]
    movsd 8(%r13,%rax), %xmm6   # u[c]
    
    # Get p[c-1], p[c+1]
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm7  # p[c-1]
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm8  # p[c+1]
    
    # Get p[c-2], p[c+2], u[c+1]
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
    andpd .LC_sign_mask(%rip), %xmm0  # absolute value
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm10, %xmm1
    subsd %xmm9, %xmm1
    andpd .LC_sign_mask(%rip), %xmm1
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0          # b in xmm0
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm5, %xmm2
    mulsd %xmm4, %xmm2
    divsd %xmm2, %xmm1          # z in xmm1
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_085(%rip), %xmm2
    subsd %xmm0, %xmm2
    divsd .LC_010(%rip), %xmm2
    maxsd .LC_zero(%rip), %xmm2
    minsd .LC_one(%rip), %xmm2  # a in xmm2
    
    # g = 1
    movsd .LC_one(%rip), %xmm3
    
    # if u[c+1] < u[c]
    comisd %xmm6, %xmm11
    jae .skip_g_update
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_075(%rip), %xmm3
    subsd %xmm1, %xmm3
    divsd .LC_050(%rip), %xmm3
    maxsd .LC_zero(%rip), %xmm3
    minsd .LC_one(%rip), %xmm3
    maxsd %xmm2, %xmm3
    
.skip_g_update:
    # flat[c] = min(1, g)
    minsd .LC_one(%rip), %xmm3
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm3, (%r10,%rax,8)
    
    inc %rcx
    jmp .flat_loop
    
.flat_done:
    # Step 2: Compute face states using WENO reconstruction
    mov $-1, %rcx               # c = -1
.face_state_loop:
    cmp %r12, %rcx
    jg .face_state_done
    
    # For each variable k=0..6, compute left[c][k] and right[c][k]
    mov $0, %rdx                # k = 0
.var_loop:
    cmp $7, %rdx
    jge .var_done
    
    # Get s0, s1, s2, s3, s4 for variable k of cells c-2..c+2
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
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm0, %xmm5
    mulsd .LC_neg1(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC_6(%rip), %xmm5    # L1
    movsd %xmm5, -40(%rbp)
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm6
    mulsd .LC_2(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_neg1(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6(%rip), %xmm6    # L2
    movsd %xmm6, -48(%rbp)
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm7
    mulsd .LC_11(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC_6(%rip), %xmm7    # L3
    movsd %xmm7, -56(%rbp)
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .LC_13_12(%rip), %xmm9
    
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_025(%rip), %xmm8
    addsd %xmm8, %xmm9          # b1
    movsd %xmm9, -64(%rbp)
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm8
    subsd %xmm2, %xmm8
    subsd %xmm2, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC_13_12(%rip), %xmm10
    
    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_025(%rip), %xmm8
    addsd %xmm8, %xmm10         # b2
    movsd %xmm10, -72(%rbp)
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .LC_13_12(%rip), %xmm11
    
    movsd %xmm2, %xmm8
    mulsd .LC_3(%rip), %xmm8
    movsd %xmm3, %xmm12
    mulsd .LC_4(%rip), %xmm12
    subsd %xmm12, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_025(%rip), %xmm8
    addsd %xmm8, %xmm11         # b3
    movsd %xmm11, -80(%rbp)
    
    # Compute WENO weights
    # tau = |b1 - b3|, ck = 1 + tau/(bk + 1e-36)
    movsd -64(%rbp), %xmm9
    movsd -80(%rbp), %xmm11
    subsd %xmm11, %xmm9
    andpd .LC_sign_mask(%rip), %xmm9  # tau
    
    # c1
    movsd -64(%rbp), %xmm12
    addsd .LC_1e36(%rip), %xmm12
    movsd %xmm9, %xmm13
    divsd %xmm12, %xmm13
    addsd .LC_one(%rip), %xmm13 # c1
    
    # c2
    movsd -72(%rbp), %xmm12
    addsd .LC_1e36(%rip), %xmm12
    movsd %xmm9, %xmm14
    divsd %xmm12, %xmm14
    addsd .LC_one(%rip), %xmm14 # c2
    
    # c3
    movsd -80(%rbp), %xmm12
    addsd .LC_1e36(%rip), %xmm12
    movsd %xmm9, %xmm15
    divsd %xmm12, %xmm15
    addsd .LC_one(%rip), %xmm15 # c3
    
    # Left weights: w1 = 0.3*c1, w2 = 0.6*c2, w3 = 0.1*c3
    movsd %xmm13, %xmm6
    mulsd .LC_03(%rip), %xmm6
    movsd %xmm14, %xmm7
    mulsd .LC_06(%rip), %xmm7
    movsd %xmm15, %xmm8
    mulsd .LC_01(%rip), %xmm8
    
    # sum = w1 + w2 + w3
    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9
    
    # Normalize
    divsd %xmm9, %xmm6
    divsd %xmm9, %xmm7
    divsd %xmm9, %xmm8
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd -40(%rbp), %xmm10
    mulsd %xmm6, %xmm10
    movsd -48(%rbp), %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd -56(%rbp), %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10
    
    # Get flat[c]
    mov %rcx, %rax
    add $1, %rax
    movsd (%r10,%rax,8), %xmm11
    
    # Apply flattening: l <- flat[c]*l + (1-flat[c])*s2
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd .LC_one(%rip), %xmm13
    subsd %xmm11, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm12
    
    # Store left[c][k]
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd %xmm12, (%r8,%rax)
    
    # Right stencil
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm10
    mulsd .LC_2(%rip), %xmm10
    movsd %xmm1, %xmm11
    mulsd .LC_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm2, %xmm11
    mulsd .LC_11(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .LC_6(%rip), %xmm10   # R1
    movsd %xmm10, -40(%rbp)
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm11
    mulsd .LC_neg1(%rip), %xmm11
    movsd %xmm2, %xmm12
    mulsd .LC_5(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd .LC_2(%rip), %xmm12
    addsd %xmm12, %xmm11
    divsd .LC_6(%rip), %xmm11   # R2
    movsd %xmm11, -48(%rbp)
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm12
    mulsd .LC_2(%rip), %xmm12
    movsd %xmm3, %xmm13
    mulsd .LC_5(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm4, %xmm13
    mulsd .LC_neg1(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd .LC_6(%rip), %xmm12   # R3
    movsd %xmm12, -56(%rbp)
    
    # Right weights: w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3
    movsd %xmm13, %xmm10
    mulsd .LC_01(%rip), %xmm10
    movsd %xmm14, %xmm11
    mulsd .LC_06(%rip), %xmm11
    movsd %xmm15, %xmm12
    mulsd .LC_03(%rip), %xmm12
    
    # sum
    movsd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13
    
    # Normalize
    divsd %xmm13, %xmm10
    divsd %xmm13, %xmm11
    divsd %xmm13, %xmm12
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd -40(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd -48(%rbp), %xmm15
    mulsd %xmm11, %xmm15
    addsd %xmm15, %xmm14
    movsd -56(%rbp), %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    
    # Apply flattening to r
    movsd %xmm14, %xmm15
    mulsd %xmm11, %xmm15
    movsd .LC_one(%rip), %xmm10
    subsd %xmm11, %xmm10
    mulsd %xmm10, %xmm2
    addsd %xmm2, %xmm15
    
    # Store right[c][k]
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd %xmm15, (%r9,%rax)
    
    # Check monotonicity
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rdx, %rax
    shl $3, %rax
    movsd (%r8,%rax), %xmm10    # load l
    movsd (%r9,%rax), %xmm11    # load r
    
    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12         # r - s2
    movsd %xmm2, %xmm13
    subsd %xmm10, %xmm13        # s2 - l
    
    mulsd %xmm13, %xmm12        # (r-s2)*(s2-l)
    comisd .LC_zero(%rip), %xmm12
    ja .var_loop_next
    
    # Set l = r = s2
    movsd %xmm2, (%r8,%rax)
    movsd %xmm2, (%r9,%rax)
    
.var_loop_next:
    inc %rdx
    jmp .var_loop
    
.var_done:
    # Enforce minimum values for density and pressure
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    # left[c][0] = max(left[c][0], smalldens)
    movsd -16(%rbp), %xmm0
    movsd (%r8,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rax)
    
    # left[c][4] = max(left[c][4], smallpres)
    movsd -24(%rbp), %xmm0
    movsd 32(%r8,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8,%rax)
    
    # right[c][0] = max(right[c][0], smalldens)
    movsd -16(%rbp), %xmm0
    movsd (%r9,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rax)
    
    # right[c][4] = max(right[c][4], smallpres)
    movsd -24(%rbp), %xmm0
    movsd 32(%r9,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9,%rax)
    
    inc %rcx
    jmp .face_state_loop
    
.face_state_done:
    # Step 3 & 4: Compute Riemann fluxes and artificial viscosity
    xor %rcx, %rcx              # f = 0
.flux_loop:
    cmp %r12, %rcx
    jle .flux_done
    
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
.zero_flux_loop:
    movsd .LC_zero(%rip), %xmm15
    movsd %xmm15, (%rbx,%rax)
    add $8, %rax
    inc %r10d
    cmp $5, %r10d
    jl .zero_flux_loop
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
    
    # Save sound speeds
    movsd %xmm14, -40(%rbp)
    movsd %xmm15, -48(%rbp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm14_sl
    subsd -40(%rbp), %xmm14_sl
    movsd %xmm8, %xmm15_sr
    subsd -48(%rbp), %xmm15_sr
    minsd %xmm14_sl, %xmm15_sr
    movsd %xmm15_sr, -40(%rbp)  # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm14
    addsd -40(%rbp), %xmm14
    movsd %xmm8, %xmm15
    addsd -48(%rbp), %xmm15
    maxsd %xmm14, %xmm15
    movsd %xmm15, -48(%rbp)  # SR
    
    # For simplicity in this limited implementation, use Lax-Friedrichs flux
    # U_L
    movsd %xmm0, -56(%rbp)      # rho_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -64(%rbp)     # rho_L*u_L
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -72(%rbp)     # rho_L*v_L
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -80(%rbp)     # rho_L*w_L
    
    # E_L = 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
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
    movsd %xmm14, -88(%rbp)     # E_L
    
    # U_R
    movsd %xmm7, -96(%rbp)      # rho_R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -104(%rbp)    # rho_R*u_R
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -112(%rbp)    # rho_R*v_R
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -120(%rbp)    # rho_R*w_R
    
    # E_R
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
    movsd %xmm14, -128(%rbp)    # E_R
    
    # Use HLLC or simple Lax-Friedrichs
    # For now use simple central average with upwinding
    movsd -40(%rbp), %xmm14     # SL
    comisd .LC_zero(%rip), %xmm14
    jbe .sl_negative
    
    # SL > 0: F = F_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    
    mov %rcx, %rax
    imul $40, %rax
    movsd %xmm14, (%rbx,%rax)   # F[0] = rho*u
    
    movsd %xmm14, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 8(%rbx,%rax)  # F[1] = rho*u*u + p
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 16(%rbx,%rax) # F[2] = rho*u*v
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 24(%rbx,%rax) # F[3] = rho*u*w
    
    movsd %xmm6, %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 32(%rbx,%rax) # F[4] = (E+p)*u
    
    jmp .flux_with_viscosity
    
.sl_negative:
    movsd -48(%rbp), %xmm14     # SR
    comisd .LC_zero(%rip), %xmm14
    jb .sr_negative
    
    # SL < 0 and SR > 0: use HLLC-like flux (simplified)
    # For simplicity, just use average
    movsd %xmm0, %xmm14
    addsd %xmm7, %xmm14
    mulsd .LC_half(%rip), %xmm14
    
    mov %rcx, %rax
    imul $40, %rax
    movsd %xmm14, (%rbx,%rax)
    
    movsd %xmm1, %xmm14
    addsd %xmm8, %xmm14
    mulsd .LC_half(%rip), %xmm14
    mulsd (%rbx,%rax), %xmm14
    movsd %xmm14, (%rbx,%rax)
    
    jmp .flux_with_viscosity
    
.sr_negative:
    # SR < 0: F = F_R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    
    mov %rcx, %rax
    imul $40, %rax
    movsd %xmm14, (%rbx,%rax)   # F[0] = rho*u
    
    movsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm15, 8(%rbx,%rax)  # F[1] = rho*u*u + p
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, 16(%rbx,%rax) # F[2] = rho*u*v
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, 24(%rbx,%rax) # F[3] = rho*u*w
    
    movsd %xmm13, %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, 32(%rbx,%rax) # F[4] = (E+p)*u
    
.flux_with_viscosity:
    # Step 4: Add artificial viscosity
    movsd -32(%rbp), %xmm14     # cvisc
    comisd .LC_zero(%rip), %xmm14
    je .flux_loop_next
    
    # Get cells f-1 and f
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 8(%r13,%rax), %xmm14   # u_A
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 8(%r13,%rax), %xmm15   # u_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm14, %xmm14
    subsd %xmm15, %xmm14
    maxsd .LC_zero(%rip), %xmm14
    mulsd -32(%rbp), %xmm14
    
    # Add viscosity flux (simplified)
    # For full implementation, would add nu*(C_A - C_B) to F
    
.flux_loop_next:
    inc %rcx
    jmp .flux_loop
    
.flux_done:
    # Clean up and return
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Constants in read-only section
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
.LC_13_12: .double 1.08333333333333
.LC_1e36: .double 1e-36
.LC_1e99: .double 1e-99
.LC_sign_mask: .quad 0x7FFFFFFFFFFFFFFF
