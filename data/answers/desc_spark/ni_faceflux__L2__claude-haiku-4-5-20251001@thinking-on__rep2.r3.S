.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    # Store parameters on stack
    lea -256(%rbp), %rsp
    movsd %xmm0, 0(%rsp)     # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    
    xor %r8d, %r8d           # face counter
    
.Lface_loop:
    cmp %r12d, %r8d
    jge .Ldone
    
    # Face f = r8, cell A = f-1, cell B = f
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %r9            # offset for cell A
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %r10           # offset for cell B
    
    # Load cell A primitives
    movsd 0(%r13,%r9), %xmm0     # rho_A
    movsd 8(%r13,%r9), %xmm1     # u_A
    movsd 16(%r13,%r9), %xmm2    # v_A
    movsd 24(%r13,%r9), %xmm3    # w_A
    movsd 32(%r13,%r9), %xmm4    # p_A
    movsd 40(%r13,%r9), %xmm5    # gamma_A
    movsd 48(%r13,%r9), %xmm6    # eps_A
    
    # Apply density and pressure floors
    movsd 8(%rsp), %xmm7
    maxsd %xmm7, %xmm0
    movsd 16(%rsp), %xmm7
    maxsd %xmm7, %xmm4
    
    # Save cell A state
    movsd %xmm0, 32(%rsp)        # rho_A
    movsd %xmm1, 40(%rsp)        # u_A
    movsd %xmm2, 48(%rsp)        # v_A
    movsd %xmm3, 56(%rsp)        # w_A
    movsd %xmm4, 64(%rsp)        # p_A
    movsd %xmm5, 72(%rsp)        # gamma_A
    movsd %xmm6, 80(%rsp)        # eps_A
    
    # Load cell B primitives
    movsd 0(%r13,%r10), %xmm0    # rho_B
    movsd 8(%r13,%r10), %xmm1    # u_B
    movsd 16(%r13,%r10), %xmm2   # v_B
    movsd 24(%r13,%r10), %xmm3   # w_B
    movsd 32(%r13,%r10), %xmm4   # p_B
    movsd 40(%r13,%r10), %xmm5   # gamma_B
    movsd 48(%r13,%r10), %xmm6   # eps_B
    
    # Apply floors to B
    movsd 8(%rsp), %xmm7
    maxsd %xmm7, %xmm0
    movsd 16(%rsp), %xmm7
    maxsd %xmm7, %xmm4
    
    # Save cell B state
    movsd %xmm0, 88(%rsp)        # rho_B
    movsd %xmm1, 96(%rsp)        # u_B
    movsd %xmm2, 104(%rsp)       # v_B
    movsd %xmm3, 112(%rsp)       # w_B
    movsd %xmm4, 120(%rsp)       # p_B
    movsd %xmm5, 128(%rsp)       # gamma_B
    movsd %xmm6, 136(%rsp)       # eps_B
    
    # Check for tiny densities and pressures
    movsd 0(%rsp), %xmm7         # tiny
    xorpd %xmm8, %xmm8
    
    movsd 32(%rsp), %xmm9        # rho_A
    cmpsd $2, %xmm7, %xmm9
    movmskpd %xmm9, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    movsd 88(%rsp), %xmm9        # rho_B
    cmpsd $2, %xmm7, %xmm9
    movmskpd %xmm9, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    movsd 64(%rsp), %xmm9        # p_A
    cmpsd $2, %xmm7, %xmm9
    movmskpd %xmm9, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    movsd 120(%rsp), %xmm9       # p_B
    cmpsd $2, %xmm7, %xmm9
    movmskpd %xmm9, %eax
    test %eax, %eax
    jnz .Lzero_flux
    
    # Compute sound speeds and wave speeds
    movsd 72(%rsp), %xmm0        # gamma_A
    movsd 64(%rsp), %xmm1        # p_A
    mulsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1        # rho_A
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0          # c_A
    
    movsd 128(%rsp), %xmm1       # gamma_B
    movsd 120(%rsp), %xmm2       # p_B
    mulsd %xmm2, %xmm1
    movsd 88(%rsp), %xmm2        # rho_B
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1          # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd 40(%rsp), %xmm2        # u_A
    movapd %xmm2, %xmm3
    subsd %xmm0, %xmm3
    
    movsd 96(%rsp), %xmm4        # u_B
    movapd %xmm4, %xmm5
    subsd %xmm1, %xmm5
    
    minsd %xmm5, %xmm3           # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movapd %xmm2, %xmm5
    addsd %xmm0, %xmm5
    
    movapd %xmm4, %xmm6
    addsd %xmm1, %xmm6
    
    maxsd %xmm6, %xmm5           # S_R
    
    # Compute fluxes F_A and F_B
    # F[0] = rho * u
    movapd %xmm2, %xmm6
    movsd 32(%rsp), %xmm7
    mulsd %xmm7, %xmm6           # F_A[0]
    
    # F[1] = rho * u^2 + p
    movapd %xmm6, %xmm8
    mulsd %xmm2, %xmm8
    movsd 64(%rsp), %xmm9
    addsd %xmm9, %xmm8           # F_A[1]
    
    # F[2] = rho * u * v
    movsd 48(%rsp), %xmm10       # v_A
    movapd %xmm6, %xmm11
    mulsd %xmm10, %xmm11         # F_A[2] (rho*u*v)
    divsd %xmm7, %xmm11          # normalize
    movapd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    mulsd %xmm10, %xmm12         # rho*u*v correct
    
    # F[3] = rho * u * w
    movsd 56(%rsp), %xmm13       # w_A
    movapd %xmm7, %xmm14
    mulsd %xmm2, %xmm14
    mulsd %xmm13, %xmm14
    
    # F[4] = (E + p) * u
    movsd 40(%rsp), %xmm8        # u_A again
    movapd %xmm2, %xmm10         # u_A^2
    mulsd %xmm2, %xmm10
    movsd 48(%rsp), %xmm11       # v_A
    movapd %xmm11, %xmm12
    mulsd %xmm11, %xmm12         # v_A^2
    addsd %xmm12, %xmm10
    movsd 56(%rsp), %xmm12       # w_A
    movapd %xmm12, %xmm13
    mulsd %xmm12, %xmm13         # w_A^2
    addsd %xmm13, %xmm10         # |u_A|^2
    mulsd $0x3fe0000000000000, %xmm10  # 0.5
    movapd %xmm10, %xmm13
    mulsd %xmm7, %xmm13
    movsd 80(%rsp), %xmm14       # eps_A
    addsd %xmm14, %xmm13         # E_A
    
    movapd %xmm13, %xmm14
    addsd %xmm9, %xmm14
    mulsd %xmm2, %xmm14          # F_A[4]
    
    # Store F_A
    movsd %xmm6, 144(%rsp)
    movsd %xmm8, 152(%rsp)
    movsd %xmm12, 160(%rsp)
    movsd %xmm14, 168(%rsp)
    movsd %xmm14, 176(%rsp)
    
    # Compute F_B (similar but with B values)
    movsd 96(%rsp), %xmm2        # u_B
    movsd 88(%rsp), %xmm7        # rho_B
    
    movapd %xmm2, %xmm6
    mulsd %xmm7, %xmm6           # rho_B*u_B = F_B[0]
    
    movapd %xmm6, %xmm8
    mulsd %xmm2, %xmm8
    movsd 120(%rsp), %xmm9       # p_B
    addsd %xmm9, %xmm8           # F_B[1]
    
    movsd 104(%rsp), %xmm10      # v_B
    movapd %xmm7, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11         # F_B[2]
    
    movsd 112(%rsp), %xmm12      # w_B
    movapd %xmm7, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13         # F_B[3]
    
    movapd %xmm2, %xmm10
    mulsd %xmm2, %xmm10          # u_B^2
    movsd 104(%rsp), %xmm14      # v_B
    movapd %xmm14, %xmm15
    mulsd %xmm14, %xmm15         # v_B^2
    addsd %xmm15, %xmm10
    movsd 112(%rsp), %xmm14      # w_B
    movapd %xmm14, %xmm15
    mulsd %xmm14, %xmm15         # w_B^2
    addsd %xmm15, %xmm10         # |u_B|^2
    mulsd $0x3fe0000000000000, %xmm10
    movapd %xmm10, %xmm15
    mulsd %xmm7, %xmm15
    movsd 136(%rsp), %xmm14      # eps_B
    addsd %xmm14, %xmm15         # E_B
    
    movapd %xmm15, %xmm14
    addsd %xmm9, %xmm14
    mulsd %xmm2, %xmm14          # F_B[4]
    
    # Store F_B
    movsd %xmm6, 184(%rsp)
    movsd %xmm8, 192(%rsp)
    movsd %xmm11, 200(%rsp)
    movsd %xmm13, 208(%rsp)
    movsd %xmm14, 216(%rsp)
    
    # HLL solver
    xorpd %xmm0, %xmm0
    cmpsd $2, %xmm0, %xmm3       # S_L < 0?
    movmskpd %xmm3, %eax
    test %eax, %eax
    jz .Lflux_from_left
    
    # S_L < 0, check S_R
    cmpsd $1, %xmm0, %xmm5       # S_R <= 0?
    movmskpd %xmm5, %eax
    test %eax, %eax
    jnz .Lflux_from_right
    
    # HLL intermediate state
    subsd %xmm3, %xmm5           # S_R - S_L
    
    movsd 144(%rsp), %xmm0       # F_A[0]
    movsd 184(%rsp), %xmm1       # F_B[0]
    
    movsd %xmm5, %xmm2
    movapd %xmm5, %xmm4
    mulsd 144(%rsp), %xmm4       # S_R * F_A[0]
    movapd %xmm3, %xmm6
    mulsd %xmm1, %xmm6           # S_L * F_B[0]
    subsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 224(%rsp)       # result[0]
    
    movapd %xmm5, %xmm4
    mulsd 152(%rsp), %xmm4
    movapd %xmm3, %xmm6
    mulsd 192(%rsp), %xmm6
    subsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 232(%rsp)       # result[1]
    
    movapd %xmm5, %xmm4
    mulsd 160(%rsp), %xmm4
    movapd %xmm3, %xmm6
    mulsd 200(%rsp), %xmm6
    subsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 240(%rsp)       # result[2]
    
    movapd %xmm5, %xmm4
    mulsd 168(%rsp), %xmm4
    movapd %xmm3, %xmm6
    mulsd 208(%rsp), %xmm6
    subsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 244(%rsp)       # result[3]
    
    movapd %xmm5, %xmm4
    mulsd 176(%rsp), %xmm4
    movapd %xmm3, %xmm6
    mulsd 216(%rsp), %xmm6
    subsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 248(%rsp)       # result[4]
    
    jmp .Ladd_visc
    
.Lflux_from_left:
    movsd 144(%rsp), %xmm0
    movsd 152(%rsp), %xmm1
    movsd 160(%rsp), %xmm2
    movsd 168(%rsp), %xmm3
    movsd 176(%rsp), %xmm4
    
    movsd %xmm0, 224(%rsp)
    movsd %xmm1, 232(%rsp)
    movsd %xmm2, 240(%rsp)
    movsd %xmm3, 244(%rsp)
    movsd %xmm4, 248(%rsp)
    jmp .Ladd_visc
    
.Lflux_from_right:
    movsd 184(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 200(%rsp), %xmm2
    movsd 208(%rsp), %xmm3
    movsd 216(%rsp), %xmm4
    
    movsd %xmm0, 224(%rsp)
    movsd %xmm1, 232(%rsp)
    movsd %xmm2, 240(%rsp)
    movsd %xmm3, 244(%rsp)
    movsd %xmm4, 248(%rsp)
    
.Ladd_visc:
    # Artificial viscosity
    movsd 24(%rsp), %xmm0        # cvisc
    movsd 40(%rsp), %xmm1        # u_A
    movsd 96(%rsp), %xmm2        # u_B
    
    subsd %xmm2, %xmm1
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1           # nu
    
    # Add viscous flux to result
    movsd 224(%rsp), %xmm0
    movsd 32(%rsp), %xmm3        # rho_A
    movsd 88(%rsp), %xmm4        # rho_B
    subsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 232(%rsp), %xmm0
    movsd 32(%rsp), %xmm2        # rho_A
    movsd 40(%rsp), %xmm3        # u_A
    mulsd %xmm3, %xmm2
    movsd 88(%rsp), %xmm4        # rho_B
    movsd 96(%rsp), %xmm5        # u_B
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 240(%rsp), %xmm0
    movsd 32(%rsp), %xmm2
    movsd 48(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 88(%rsp), %xmm4
    movsd 104(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 240(%rsp)
    
    movsd 244(%rsp), %xmm0
    movsd 32(%rsp), %xmm2
    movsd 56(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 88(%rsp), %xmm4
    movsd 112(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 244(%rsp)
    
    movsd 248(%rsp), %xmm0
    movsd 32(%rsp), %xmm2
    movsd 40(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 48(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 56(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd $0x3fe0000000000000, %xmm3
    mulsd %xmm2, %xmm3
    movsd 80(%rsp), %xmm4
    addsd %xmm4, %xmm3           # E_A
    
    movsd 88(%rsp), %xmm2
    movsd 96(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    movsd 104(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 112(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd $0x3fe0000000000000, %xmm4
    movapd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    movsd 136(%rsp), %xmm6
    addsd %xmm6, %xmm5           # E_B
    
    subsd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 248(%rsp)
    
    jmp .Lwrite_flux
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 224(%rsp)
    movsd %xmm0, 232(%rsp)
    movsd %xmm0, 240(%rsp)
    movsd %xmm0, 244(%rsp)
    movsd %xmm0, 248(%rsp)
    
.Lwrite_flux:
    mov %r8, %rax
    imul $40, %rax
    
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 0(%rbx,%rax)
    
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    
    movsd 244(%rsp), %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r8
    jmp .Lface_loop
    
.Ldone:
    lea (%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
