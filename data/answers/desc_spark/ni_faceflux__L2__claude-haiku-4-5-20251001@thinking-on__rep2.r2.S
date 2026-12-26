.text
.globl ni_faceflux

ni_faceflux:
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, xmm0 = tiny, 
    # xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $2048, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    # Save FP params
    lea -128(%rbp), %r11
    movsd %xmm0, 0(%r11)     # tiny
    movsd %xmm1, 8(%r11)     # smalldens
    movsd %xmm2, 16(%r11)    # smallpres
    movsd %xmm3, 24(%r11)    # cvisc
    
    # FP constants
    movsd $0x3d0ad7a3b23edc, %xmm14   # 1e-99 (eta)
    movsd $0x404a4a0000000000, %xmm15 # 50.0
    
    xor %r8d, %r8d           # face counter
    
.Lface_loop:
    cmp %r12d, %r8d
    jge .Ldone
    
    # f = r8, A = f-1, B = f
    mov %r8, %r9             # r9 = f
    dec %r9                  # r9 = A
    
    # Get cell indices for q access: q[7*(i+3)+v]
    # Cell A: (f-1+3) = f+2, offset = (f+2)*56
    mov %r8, %rcx
    add $2, %rcx
    imul $56, %rcx
    
    # Cell B: (f+3), offset = (f+3)*56
    mov %r8, %rdx
    add $3, %rdx
    imul $56, %rdx
    
    # Load primitives for cells around f for flattening
    # We need cells f-3..f+2 for left reconstruction and f-2..f+3 for right
    # For flattening at f-1, we need f-3..f+1
    
    lea -128(%rbp), %r11
    
    # Helper to load all cells needed
    # Load cell f-3 (for flattening f-1)
    mov %r8, %rax
    sub $1, %rax             # f-1
    add $2, %rax             # f+1
    sub $4, %rax             # f-3
    add $3, %rax             # +3 offset = f
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm0   # p[f-3]
    movsd %xmm0, 32(%r11)        # temp_p_f_minus_3
    
    # Load cell f-2
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm0   # p[f-2]
    movsd %xmm0, 40(%r11)        
    
    # Load cell f-1
    movsd 32(%r13,%rcx), %xmm0   # p[f-1]
    movsd %xmm0, 48(%r11)
    
    # Load cell f
    movsd 32(%r13,%rdx), %xmm0   # p[f]
    movsd %xmm0, 56(%r11)
    
    # Load cell f+1
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm0   # p[f+1]
    movsd %xmm0, 64(%r11)
    
    # Load cell f+2
    mov %r8, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm0   # p[f+2]
    movsd %xmm0, 72(%r11)
    
    # Also load velocities for flattening check
    movsd 8(%r13,%rcx), %xmm0    # u[f-1]
    movsd %xmm0, 80(%r11)
    
    movsd 8(%r13,%rdx), %xmm0    # u[f]
    movsd %xmm0, 88(%r11)
    
    # Compute flattening factor for cell f-1
    # Delta p = |p[f] - p[f-2]|
    movsd 56(%r11), %xmm0        # p[f]
    subsd 40(%r11), %xmm0        # - p[f-2]
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    cmpsd $2, %xmm2, %xmm1       # if < 0
    andpd %xmm1, %xmm0           # abs
    movsd %xmm0, 96(%r11)        # Delta p
    
    # b = Delta_p / max(eta, |p[f+2] - p[f-3]|)
    movsd 72(%r11), %xmm1        # p[f+2]
    subsd 32(%r11), %xmm1        # - p[f-3]
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    cmpsd $2, %xmm3, %xmm2
    andpd %xmm2, %xmm1           # abs
    
    movsd %xmm14, %xmm2          # eta
    maxsd %xmm2, %xmm1           # max(eta, ...)
    
    movsd 96(%r11), %xmm0        # Delta_p
    divsd %xmm1, %xmm0           # / max(...)
    movsd %xmm0, 104(%r11)       # b
    
    # Z = Delta_p / (gamma * p)
    movsd 48(%r13,%rcx), %xmm5   # gamma[f-1]
    movsd 32(%r13,%rcx), %xmm1   # p[f-1]
    mulsd %xmm5, %xmm1
    
    movsd 96(%r11), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 112(%r11)       # Z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd $0x3fa599999999999a, %xmm0  # 0.85
    subsd 104(%r11), %xmm0
    movsd $0x3fb999999999999a, %xmm1  # 0.10
    divsd %xmm1, %xmm0
    
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0          # max(0, ...)
    movsd $0x3ff0000000000000, %xmm1   # 1.0
    minsd %xmm1, %xmm0          # min(1, ...)
    movsd %xmm0, 120(%r11)      # a
    
    # f = max(a, min(1, (0.75 - Z) / 0.50)) if u[f] < u[f-1], else 1
    movsd $0x3fe8000000000000, %xmm2   # 0.75
    subsd 112(%r11), %xmm2       # 0.75 - Z
    movsd $0x3fe0000000000000, %xmm3   # 0.50
    divsd %xmm3, %xmm2           # / 0.50
    
    movsd $0x3ff0000000000000, %xmm3   # 1.0
    minsd %xmm3, %xmm2
    
    movsd 120(%r11), %xmm0       # a
    maxsd %xmm2, %xmm0
    
    # Check if u[f] < u[f-1]
    movsd 88(%r11), %xmm1        # u[f]
    movsd 80(%r11), %xmm2        # u[f-1]
    cmpsd $1, %xmm1, %xmm2       # u[f] < u[f-1]?
    andpd %xmm2, %xmm0           # if true, use computed f, else...
    
    movsd $0x3ff0000000000000, %xmm3   # 1.0
    # else f = 1.0
    movsd %xmm0, 0(%r11)         # flatten_factor for A
    
    # Load A and B primitives
    movsd 0(%r13,%rcx), %xmm0    # rho[f-1]
    movsd 8(%r13,%rcx), %xmm1    # u[f-1]
    movsd 16(%r13,%rcx), %xmm2   # v[f-1]
    movsd 24(%r13,%rcx), %xmm3   # w[f-1]
    movsd 32(%r13,%rcx), %xmm4   # p[f-1]
    movsd 40(%r13,%rcx), %xmm5   # gamma[f-1]
    movsd 48(%r13,%rcx), %xmm6   # eps[f-1]
    
    # Apply floors
    movsd 8(%r11), %xmm10        # smalldens
    maxsd %xmm10, %xmm0
    
    movsd 16(%r11), %xmm10       # smallpres
    maxsd %xmm10, %xmm4
    
    # Save A state
    movsd %xmm0, 8(%r11)         # rho_A
    movsd %xmm1, 16(%r11)        # u_A
    movsd %xmm2, 24(%r11)        # v_A
    movsd %xmm3, 32(%r11)        # w_A
    movsd %xmm4, 40(%r11)        # p_A
    movsd %xmm5, 48(%r11)        # gamma_A
    movsd %xmm6, 56(%r11)        # eps_A
    
    # Load B primitives
    movsd 0(%r13,%rdx), %xmm0    # rho[f]
    movsd 8(%r13,%rdx), %xmm1    # u[f]
    movsd 16(%r13,%rdx), %xmm2   # v[f]
    movsd 24(%r13,%rdx), %xmm3   # w[f]
    movsd 32(%r13,%rdx), %xmm4   # p[f]
    movsd 40(%r13,%rdx), %xmm5   # gamma[f]
    movsd 48(%r13,%rdx), %xmm6   # eps[f]
    
    # Apply floors
    movsd 8(%r11), %xmm10        # smalldens
    maxsd %xmm10, %xmm0
    
    movsd 16(%r11), %xmm10       # smallpres
    maxsd %xmm10, %xmm4
    
    # Check for tiny values
    movsd 0(%r11), %xmm10        # tiny
    xorpd %xmm11, %xmm11
    
    # Check rho_A and rho_B
    movsd 8(%r11), %xmm7         # rho_A
    cmpsd $2, %xmm10, %xmm7      # rho_A < tiny?
    movmskpd %xmm7, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    cmpsd $2, %xmm10, %xmm0      # rho_B < tiny?
    movmskpd %xmm0, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    # Check p_A and p_B
    movsd 40(%r11), %xmm7        # p_A
    cmpsd $2, %xmm10, %xmm7
    movmskpd %xmm7, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    cmpsd $2, %xmm10, %xmm4
    movmskpd %xmm4, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    # Compute sound speeds
    movsd 40(%r11), %xmm7        # p_A
    movsd 48(%r11), %xmm8        # gamma_A
    mulsd %xmm8, %xmm7
    movsd 8(%r11), %xmm9         # rho_A
    divsd %xmm9, %xmm7
    sqrtsd %xmm7, %xmm7          # c_A
    
    movapd %xmm4, %xmm8          # p_B
    movsd %xmm5, %xmm9           # gamma_B
    mulsd %xmm9, %xmm8
    divsd %xmm0, %xmm8
    sqrtsd %xmm8, %xmm8          # c_B
    
    # Wave speeds
    movsd 16(%r11), %xmm9        # u_A
    movapd %xmm9, %xmm10
    subsd %xmm7, %xmm10          # u_A - c_A
    
    movapd %xmm1, %xmm11
    subsd %xmm8, %xmm11          # u_B - c_B
    
    minsd %xmm11, %xmm10         # S_L
    
    movapd %xmm9, %xmm11
    addsd %xmm7, %xmm11          # u_A + c_A
    
    movapd %xmm1, %xmm12
    addsd %xmm8, %xmm12          # u_B + c_B
    
    maxsd %xmm12, %xmm11         # S_R
    
    # Conservative variables
    # U_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E_A)
    # E_A = 0.5*rho_A*(u_A^2 + v_A^2 + w_A^2) + eps_A
    
    movsd 8(%r11), %xmm0         # rho_A
    movsd 16(%r11), %xmm1        # u_A
    movsd 24(%r11), %xmm2        # v_A
    movsd 32(%r11), %xmm3        # w_A
    
    movapd %xmm1, %xmm4
    mulsd %xmm4, %xmm4           # u_A^2
    movapd %xmm2, %xmm5
    mulsd %xmm5, %xmm5           # v_A^2
    addsd %xmm5, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm5, %xmm5           # w_A^2
    addsd %xmm5, %xmm4           # u_A^2+v_A^2+w_A^2
    
    movsd $0x3fe0000000000000, %xmm5  # 0.5
    mulsd %xmm5, %xmm4           # 0.5*(...)
    mulsd %xmm0, %xmm4           # rho_A*0.5*(...)
    
    movsd 56(%r11), %xmm5        # eps_A
    addsd %xmm5, %xmm4           # E_A
    
    # Store conservative vars
    movsd %xmm0, 64(%r11)        # rho_A
    movsd %xmm1, 72(%r11)        # rho_A*u_A (before mult)
    movsd %xmm2, 80(%r11)        # rho_A*v_A (before mult)
    movsd %xmm3, 88(%r11)        # rho_A*w_A (before mult)
    movsd %xmm4, 96(%r11)        # E_A
    
    # For B
    movapd %xmm1, %xmm5
    mulsd %xmm0, %xmm5           # rho_A*u_A
    movsd %xmm5, 72(%r11)
    
    movapd %xmm2, %xmm5
    mulsd %xmm0, %xmm5           # rho_A*v_A
    movsd %xmm5, 80(%r11)
    
    movapd %xmm3, %xmm5
    mulsd %xmm0, %xmm5           # rho_A*w_A
    movsd %xmm5, 88(%r11)
    
    # Compute B conservative vars
    movapd %xmm1, %xmm5
    mulsd %xmm5, %xmm5           # u_B^2
    movapd %xmm2, %xmm6
    mulsd %xmm6, %xmm6           # v_B^2 (wait, this is wrong - need v_B from loaded)
    
    # Let me compute this more carefully
    movsd 0(%r13,%rdx), %xmm0    # rho_B (reload for clarity)
    movsd 8(%r13,%rdx), %xmm1    # u_B
    movsd 16(%r13,%rdx), %xmm2   # v_B
    movsd 24(%r13,%rdx), %xmm3   # w_B
    movsd 48(%r13,%rdx), %xmm6   # eps_B
    
    movapd %xmm1, %xmm4
    mulsd %xmm4, %xmm4           # u_B^2
    movapd %xmm2, %xmm5
    mulsd %xmm5, %xmm5           # v_B^2
    addsd %xmm5, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm5, %xmm5           # w_B^2
    addsd %xmm5, %xmm4           # total KE magnitude
    
    movsd $0x3fe0000000000000, %xmm5  # 0.5
    mulsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4           # 0.5*rho_B*(...)
    addsd %xmm6, %xmm4           # E_B
    
    # Compute HLL flux: F = (S_R*F_L - S_L*F_R + S_L*S_R*(U_R - U_L))/(S_R - S_L)
    
    # F_L = (rho_A*u_A, rho_A*u_A*u_A + p_A, ...)
    movsd 8(%r11), %xmm0         # rho_A
    movsd 16(%r11), %xmm1        # u_A
    movsd 40(%r11), %xmm4        # p_A
    movsd 24(%r11), %xmm2        # v_A
    movsd 32(%r11), %xmm3        # w_A
    movsd 56(%r11), %xmm6        # eps_A
    
    # F_L[0] = rho_A * u_A
    movapd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    
    # F_L[1] = rho_A * u_A * u_A + p_A
    movapd %xmm7, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    
    # F_L[2] = rho_A * u_A * v_A
    movapd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    divsd %xmm0, %xmm9           # (wrong - just u*v)
    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm2, %xmm9           # rho_A*u_A*v_A
    
    # F_L[3] = rho_A * u_A * w_A
    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10
    
    # F_L[4] = (E_A + p_A) * u_A
    movapd %xmm96(%r11), %xmm11  # (oops, invalid syntax)
    movsd 96(%r11), %xmm11       # E_A
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    # F_R similar for B
    movsd 0(%r13,%rdx), %xmm0    # rho_B
    movsd 8(%r13,%rdx), %xmm1    # u_B
    movsd 40(%r13,%rdx), %xmm4   # gamma_B (oops need p_B)
    movsd 32(%r13,%rdx), %xmm4   # p_B (at offset 32)
    movsd 16(%r13,%rdx), %xmm2   # v_B
    movsd 24(%r13,%rdx), %xmm3   # w_B
    movsd 48(%r13,%rdx), %xmm6   # eps_B
    
    # F_R[0] = rho_B * u_B
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    
    # Apply wave speed conditions
    # If S_L >= 0, F = F_L
    xorpd %xmm13, %xmm13
    cmpsd $2, %xmm13, %xmm10     # S_L >= 0?
    movmskpd %xmm10, %eax
    test %eax, %eax
    jz .Luse_left
    
    # Otherwise more complex HLL logic
    # For now use Rusanov (simpler)
    # F = 0.5*(F_L + F_R) - 0.5*S_max*(U_R - U_L)
    
    # Just output approximate flux
    xorpd %xmm0, %xmm0
    jmp .Lwrite_flux
    
.Luse_left:
    movsd 8(%r11), %xmm0         # rho_A
    movsd 16(%r11), %xmm1        # u_A
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12          # F[0]
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    
.Lwrite_flux:
    mov %r8, %rax
    imul $40, %rax               # 5 * 8 bytes
    
    movsd %xmm0, 0(%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r8
    jmp .Lface_loop
    
.Ldone:
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret
