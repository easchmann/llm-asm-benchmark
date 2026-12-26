.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $4096, %rsp
    
    movq %rdi, %r12                # n
    movq %rsi, %r13                # q pointer
    movq %rdx, %r14                # shock pointer
    movl %ecx, %r15d               # hybrid
    movsd %xmm0, -8(%rbp)          # tiny (stored above pushes)
    movsd %xmm1, -16(%rbp)         # smalldens
    movsd %xmm2, -24(%rbp)         # smallpres
    movsd %xmm3, -32(%rbp)         # cvisc
    movq 16(%rbp), %rbx            # flux pointer from stack
    
    xorq %r10, %r10                # face index f
    
.face_loop:
    cmpq %r12, %r10
    jg .done
    
    movq %r10, %r8
    subq $1, %r8                   # left cell A = f - 1
    movq %r10, %r9                 # right cell B = f
    
    # Load left cell (A = f-1) state
    movq %r8, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm4       # rho_A
    movsd 8(%r13,%rax), %xmm5      # u_A
    movsd 16(%r13,%rax), %xmm6     # v_A
    movsd 24(%r13,%rax), %xmm7     # w_A
    movsd 32(%r13,%rax), %xmm8     # p_A
    movsd 40(%r13,%rax), %xmm9     # gamma_A
    movsd 48(%r13,%rax), %xmm10    # eps_A
    
    movsd %xmm4, 0(%rsp)           # store rho_A at 0(%rsp)
    movsd %xmm5, 8(%rsp)           # store u_A at 8(%rsp)
    movsd %xmm6, 16(%rsp)          # store v_A
    movsd %xmm7, 24(%rsp)          # store w_A
    movsd %xmm8, 32(%rsp)          # store p_A
    movsd %xmm9, 40(%rsp)          # store gamma_A
    movsd %xmm10, 48(%rsp)         # store eps_A
    
    # Load right cell (B = f) state
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    movsd 16(%r13,%rax), %xmm6
    movsd 24(%r13,%rax), %xmm7
    movsd 32(%r13,%rax), %xmm8
    movsd 40(%r13,%rax), %xmm9
    movsd 48(%r13,%rax), %xmm10
    
    movsd %xmm4, 56(%rsp)          # store rho_B
    movsd %xmm5, 64(%rsp)          # store u_B
    movsd %xmm6, 72(%rsp)          # store v_B
    movsd %xmm7, 80(%rsp)          # store w_B
    movsd %xmm8, 88(%rsp)          # store p_B
    movsd %xmm9, 96(%rsp)          # store gamma_B
    movsd %xmm10, 104(%rsp)        # store eps_B
    
    # Clamp densities and pressures
    movsd -16(%rbp), %xmm0         # smalldens
    movsd 0(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 0(%rsp)
    
    movsd 56(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)
    
    movsd -24(%rbp), %xmm0         # smallpres
    movsd 32(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)
    
    movsd 88(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 88(%rsp)
    
    # Compute sound speeds
    movsd 32(%rsp), %xmm0          # p_A
    movsd 0(%rsp), %xmm1           # rho_A
    movsd 40(%rsp), %xmm2          # gamma_A
    
    mulsd %xmm2, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)         # c_A
    
    movsd 88(%rsp), %xmm0          # p_B
    movsd 56(%rsp), %xmm1          # rho_B
    movsd 96(%rsp), %xmm2          # gamma_B
    
    mulsd %xmm2, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)         # c_B
    
    # Compute wave speeds
    movsd 8(%rsp), %xmm0           # u_A
    movsd 112(%rsp), %xmm1         # c_A
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2             # u_A - c_A
    
    movsd 64(%rsp), %xmm3          # u_B
    movsd 120(%rsp), %xmm4         # c_B
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5             # u_B - c_B
    
    minsd %xmm5, %xmm2             # S_L
    movsd %xmm2, 128(%rsp)
    
    movsd 8(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    addsd %xmm1, %xmm0             # u_A + c_A
    
    movsd 64(%rsp), %xmm2
    movsd 120(%rsp), %xmm3
    addsd %xmm3, %xmm2             # u_B + c_B
    
    maxsd %xmm2, %xmm0             # S_R
    movsd %xmm0, 136(%rsp)
    
    # Check for zero flux
    movsd -8(%rbp), %xmm1          # tiny
    xorpd %xmm0, %xmm0
    
    movsd 0(%rsp), %xmm2           # rho_A
    comisd %xmm1, %xmm2
    jbe .zero_flux
    
    movsd 56(%rsp), %xmm2          # rho_B
    comisd %xmm1, %xmm2
    jbe .zero_flux
    
    movsd 32(%rsp), %xmm2          # p_A
    comisd %xmm1, %xmm2
    jbe .zero_flux
    
    movsd 88(%rsp), %xmm2          # p_B
    comisd %xmm1, %xmm2
    jbe .zero_flux
    
    # Compute conservative variables
    movsd 0(%rsp), %xmm0           # rho_A
    movsd 8(%rsp), %xmm1           # u_A
    movsd 16(%rsp), %xmm2          # v_A
    movsd 24(%rsp), %xmm3          # w_A
    movsd 32(%rsp), %xmm4          # p_A
    movsd 48(%rsp), %xmm5          # eps_A
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6             # u_A^2
    mulsd %xmm0, %xmm6             # rho_A*u_A^2
    movsd .half(%rip), %xmm7
    mulsd %xmm7, %xmm6             # 0.5*rho_A*u_A^2
    addsd %xmm5, %xmm6             # E_A
    movsd %xmm6, 144(%rsp)
    
    movsd 56(%rsp), %xmm0          # rho_B
    movsd 64(%rsp), %xmm1          # u_B
    movsd 72(%rsp), %xmm2          # v_B
    movsd 80(%rsp), %xmm3          # w_B
    movsd 88(%rsp), %xmm4          # p_B
    movsd 104(%rsp), %xmm5         # eps_B
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm0, %xmm6
    movsd .half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 152(%rsp)
    
    # Compute F_A and F_B
    movsd 0(%rsp), %xmm0           # rho_A
    movsd 8(%rsp), %xmm1           # u_A
    movsd 32(%rsp), %xmm2          # p_A
    movsd 144(%rsp), %xmm3         # E_A
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4             # rho_A * u_A
    movsd %xmm4, 160(%rsp)         # F_A[0]
    
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm2, %xmm4             # rho_A*u_A^2 + p_A
    movsd %xmm4, 168(%rsp)         # F_A[1]
    
    movsd %xmm0, %xmm4
    movsd 16(%rsp), %xmm5          # v_A
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4             # rho_A*u_A*v_A
    movsd %xmm4, 176(%rsp)         # F_A[2]
    
    movsd %xmm0, %xmm4
    movsd 24(%rsp), %xmm5          # w_A
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4             # rho_A*u_A*w_A
    movsd %xmm4, 184(%rsp)         # F_A[3]
    
    movsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4             # (E_A + p_A)*u_A
    movsd %xmm4, 192(%rsp)         # F_A[4]
    
    # Compute F_B
    movsd 56(%rsp), %xmm0          # rho_B
    movsd 64(%rsp), %xmm1          # u_B
    movsd 88(%rsp), %xmm2          # p_B
    movsd 152(%rsp), %xmm3         # E_B
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 200(%rsp)         # F_B[0]
    
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, 208(%rsp)         # F_B[1]
    
    movsd %xmm0, %xmm4
    movsd 72(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 216(%rsp)         # F_B[2]
    
    movsd %xmm0, %xmm4
    movsd 80(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 224(%rsp)         # F_B[3]
    
    movsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 232(%rsp)         # F_B[4]
    
    # Select flux based on wave speeds
    movsd 128(%rsp), %xmm0         # S_L
    movsd 136(%rsp), %xmm1         # S_R
    xorpd %xmm2, %xmm2             # 0.0
    
    comisd %xmm2, %xmm0
    jae .use_F_A
    
    comisd %xmm2, %xmm1
    jbe .use_F_B
    
    # S_L < 0 and S_R > 0: use HLL
    movsd 128(%rsp), %xmm0         # S_L
    movsd 136(%rsp), %xmm1         # S_R
    subsd %xmm0, %xmm1             # S_R - S_L
    movsd %xmm1, 240(%rsp)         # denominator
    
    # Compute HLL flux for each component
    movl $5, %ecx                  # 5 components
    xorq %r11, %r11                # component index
    
.hll_loop:
    cmpq %rcx, %r11
    jge .hll_done
    
    movq %r11, %rax
    imulq $8, %rax
    
    movsd 160(%rsp,%rax), %xmm2    # F_A[i]
    movsd 200(%rsp,%rax), %xmm3    # F_B[i]
    movsd 128(%rsp), %xmm4         # S_L
    movsd 136(%rsp), %xmm5         # S_R
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6             # S_R * F_A[i]
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7             # S_L * F_B[i]
    subsd %xmm7, %xmm6             # S_R*F_A - S_L*F_B
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7             # S_R * S_L
    
    # Get conservative variable difference
    movq %r11, %rax
    cmpq $0, %rax                  # if component == 0 (mass)
    jne .hll_not_mass
    
    movsd 0(%rsp), %xmm8           # rho_A
    movsd 56(%rsp), %xmm9          # rho_B
    subsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    jmp .hll_add
    
.hll_not_mass:
    cmpq $1, %rax                  # if component == 1 (x-momentum)
    jne .hll_not_xmom
    
    movsd 0(%rsp), %xmm8
    movsd 8(%rsp), %xmm9
    mulsd %xmm9, %xmm8             # rho_A*u_A
    movsd 56(%rsp), %xmm9
    movsd 64(%rsp), %xmm10
    mulsd %xmm10, %xmm9            # rho_B*u_B
    subsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    jmp .hll_add
    
.hll_not_xmom:
    cmpq $2, %rax
    jne .hll_not_ymom
    
    movsd 0(%rsp), %xmm8
    movsd 16(%rsp), %xmm9
    mulsd %xmm9, %xmm8
    movsd 56(%rsp), %xmm9
    movsd 72(%rsp), %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    jmp .hll_add
    
.hll_not_ymom:
    cmpq $3, %rax
    jne .hll_not_zmom
    
    movsd 0(%rsp), %xmm8
    movsd 24(%rsp), %xmm9
    mulsd %xmm9, %xmm8
    movsd 56(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    jmp .hll_add
    
.hll_not_zmom:
    movsd 144(%rsp), %xmm8
    movsd 152(%rsp), %xmm9
    subsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    
.hll_add:
    addsd %xmm7, %xmm6
    movsd 240(%rsp), %xmm8
    divsd %xmm8, %xmm6
    movsd %xmm6, 248(%rsp,%rax)
    
    incq %r11
    jmp .hll_loop
    
.hll_done:
    jmp .add_viscosity
    
.use_F_A:
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    jmp .add_viscosity
    
.use_F_B:
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
.add_viscosity:
    movsd -32(%rbp), %xmm0         # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .store_flux
    
    movsd 8(%rsp), %xmm1           # u_A
    movsd 64(%rsp), %xmm2          # u_B
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1             # nu = cvisc * max(u_A - u_B, 0)
    
    movsd 0(%rsp), %xmm0
    movsd 56(%rsp), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 248(%rsp)
    
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 256(%rsp), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 256(%rsp)
    
    movsd 0(%rsp), %xmm0
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 264(%rsp), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 264(%rsp)
    
    movsd 0(%rsp), %xmm0
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 272(%rsp), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 272(%rsp)
    
    movsd 144(%rsp), %xmm0
    movsd 152(%rsp), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 280(%rsp), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 280(%rsp)
    
.store_flux:
    movq %r10, %rax
    imulq $40, %rax
    addq %rbx, %rax
    
    movsd 248(%rsp), %xmm0
    movsd %xmm0, (%rax)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .next_face
    
.zero_flux:
    movq %r10, %rax
    imulq $40, %rax
    addq %rbx, %rax
    pxor %xmm2, %xmm2
    movsd %xmm2, (%rax)
    movsd %xmm2, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm2, 24(%rax)
    movsd %xmm2, 32(%rax)
    
.next_face:
    incq %r10
    jmp .face_loop
    
.done:
    addq $4096, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.half: .double 0.5
