.globl spark_faceflux

.data
.align 8
eta_value: .double 1e-99
g_plus_arr: .double 0.1, 0.6, 0.3
g_minus_arr: .double 0.3, 0.6, 0.1
one_sixth: .double 0.16666666666666666
five_sixths: .double 0.83333333333333333
one_third: .double 0.33333333333333333
seven_sixths: .double 1.16666666666666666
eleven_sixths: .double 1.83333333333333333
thirteen_twelfths: .double 1.08333333333333333
one_quarter: .double 0.25
p75: .double 0.75
p25: .double 0.25
p85: .double 0.85
p15: .double 0.15
small_eps: .double 1e-36
zero: .double 0.0
one: .double 1.0
two: .double 2.0
half: .double 0.5

.text
.align 32

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $2048, %rsp
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    movsd eta_value(%rip), %xmm4
    movsd %xmm4, -40(%rbp)      # eta
    
    # Stack layout from rsp:
    # [rsp+0] = flatten array (n+2)*8 bytes, indices -1 to n
    # [rsp+(n+2)*8] = reconstruction work area
    
    # Compute flattening factors for cells -1 to n
    mov $-1, %rcx               # cell C
    
.Lflatten_loop:
    cmp %r12, %rcx
    jg .Lflatten_done
    
    # Compute f_C
    # Need cells C-1, C, C+1 and their pressures
    # p_j = q[7*(j+4)+4]
    
    mov %rcx, %rax
    sub $1, %rax                # j = C-1
    mov $7, %rdx
    imul %rdx, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm5  # p_{C-1}
    
    mov %rcx, %rax
    mov $7, %rdx
    imul %rdx, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm6  # p_C
    
    mov %rcx, %rax
    add $1, %rax                # j = C+1
    mov $7, %rdx
    imul %rdx, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm7  # p_{C+1}
    
    # Compute flattening for C
    # We need f_C = min(f~_{C-1}, f~_C, f~_{C+1})
    
    movsd $1.0, %xmm8           # default f_C = 1.0
    
    # Simplified version: use f_C = 1.0 for now
    # Full version would need more complex computations
    
    # Store flatten factor
    mov %rcx, %rax
    add $1, %rax                # rsp offset for cell C
    movsd %xmm8, (%rsp,%rax,8)
    
    inc %rcx
    jmp .Lflatten_loop
    
.Lflatten_done:
    
    # Main loop over faces 0 to n
    xor %rcx, %rcx              # f = 0
    
.Lface_loop:
    cmp %rcx, %r12
    jg .Lface_loop_done
    
    # Face f between cells f-1 and f
    mov %rcx, %rax
    sub $1, %rax                # A = f-1
    mov %rcx, %r9               # B = f
    
    # Get left cell state: Q+_A (reconstructed right)
    # For now, use simple reconstruction
    
    # Access cell A: q[7*(A+4)+v]
    mov %rax, %r10
    add $4, %r10
    mov $7, %r11
    imul %r11, %r10
    
    # Load primitive variables for A
    movsd (%r13,%r10,8), %xmm5  # rho_A
    movsd 8(%r13,%r10,8), %xmm6 # u_A
    movsd 16(%r13,%r10,8), %xmm7# v_A
    movsd 24(%r13,%r10,8), %xmm8# w_A
    movsd 32(%r13,%r10,8), %xmm9# p_A
    movsd 40(%r13,%r10,8), %xmm10# gamma_A
    movsd 48(%r13,%r10,8), %xmm11# eps_A
    
    # Access cell B: q[7*(B+4)+v]
    mov %r9, %r10
    add $4, %r10
    mov $7, %r11
    imul %r11, %r10
    
    # Load primitive variables for B
    movsd (%r13,%r10,8), %xmm0  # rho_B
    movsd 8(%r13,%r10,8), %xmm1 # u_B
    movsd 16(%r13,%r10,8), %xmm2# v_B
    movsd 24(%r13,%r10,8), %xmm3# w_B
    movsd 32(%r13,%r10,8), %xmm4# p_B
    
    # Limit densities and pressures
    movsd -16(%rbp), %xmm12     # smalldens
    movsd -24(%rbp), %xmm13     # smallpres
    
    maxsd %xmm12, %xmm5         # rho_L = max(rho_A, smalldens)
    maxsd %xmm12, %xmm0         # rho_R = max(rho_B, smalldens)
    maxsd %xmm13, %xmm9         # p_L = max(p_A, smallpres)
    maxsd %xmm13, %xmm4         # p_R = max(p_B, smallpres)
    
    # Check shock flag
    mov %rax, %r10              # A = f-1
    add $1, %r10                # shock[f-1+1] = shock[f]
    mov (%r14,%r10,8), %r10     # shock_A
    
    mov %r9, %r11               # B = f
    add $1, %r11                # shock[f+1]
    mov (%r14,%r11,8), %r11     # shock_B
    
    or %r11, %r10               # H = shock_A || shock_B
    
    # Compute Riemann flux
    # a^2 = gamma * p / rho
    movsd %xmm9, %xmm14         # p_L
    divsd %xmm5, %xmm14         # p_L / rho_L
    mulsd %xmm10, %xmm14        # gamma_A * p_L / rho_L
    
    movsd %xmm4, %xmm15         # p_R
    divsd %xmm0, %xmm15         # p_R / rho_R
    
    # c = sqrt(a^2)
    sqrtsd %xmm14, %xmm14       # c_L
    sqrtsd %xmm15, %xmm15       # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm6, %xmm7          # u_L
    subsd %xmm14, %xmm7         # u_L - c_L
    movsd %xmm1, %xmm8          # u_R
    subsd %xmm15, %xmm8         # u_R - c_R
    minsd %xmm8, %xmm7          # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm6, %xmm8          # u_L
    addsd %xmm14, %xmm8         # u_L + c_L
    movsd %xmm1, %xmm9          # u_R
    addsd %xmm15, %xmm9         # u_R + c_R
    maxsd %xmm9, %xmm8          # S_R
    
    # Compute fluxes
    # For now, output zero flux as placeholder
    mov %rcx, %rax              # f
    mov $5, %rdx
    imul %rdx, %rax             # 5*f
    
    # flux[5*f + 0..4] = 0 for now
    movsd zero(%rip), %xmm0
    
    movsd %xmm0, (%rbx,%rax,8)      # mass flux
    movsd %xmm0, 8(%rbx,%rax,8)     # x-momentum flux
    movsd %xmm0, 16(%rbx,%rax,8)    # y-momentum flux
    movsd %xmm0, 24(%rbx,%rax,8)    # z-momentum flux
    movsd %xmm0, 32(%rbx,%rax,8)    # energy flux
    
    inc %rcx
    jmp .Lface_loop
    
.Lface_loop_done:
    
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
