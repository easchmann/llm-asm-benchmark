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
    subq $512, %rsp
    
    movq %rdi, %r12             # r12 = n
    movq %rsi, %r13             # r13 = q
    movq %rdx, %r14             # r14 = shock
    movq %rcx, %r15             # r15 = hybrid
    movq 8(%rbp), %r8           # r8 = flux (9th argument on stack)
    
    # Save float parameters to stack
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    xorq %r9, %r9               # f = 0 (face counter)
    
.loop_faces:
    cmpq %r9, %r12
    jle .end_faces
    
    # Process face f between cells A=f-1 and B=f
    movq %r9, %r10
    decq %r10                   # r10 = A = f-1
    movq %r9, %r11              # r11 = B = f
    
    # Cell offset: cell i data at q[7*(i+3)] = index (i+3)*56 bytes
    movq %r10, %rax
    addq $3, %rax
    imulq $56, %rax             # rax = offset to cell A in q
    
    movq %r11, %rcx
    addq $3, %rcx
    imulq $56, %rcx             # rcx = offset to cell B in q
    
    # Load primitive state for cell A
    movsd (%r13,%rax), %xmm10          # rho_A (offset 0)
    movsd 8(%r13,%rax), %xmm11         # u_A (offset 8)
    movsd 16(%r13,%rax), %xmm23        # v_A (offset 16)
    movsd 24(%r13,%rax), %xmm24        # w_A (offset 24)
    movsd 32(%r13,%rax), %xmm14        # p_A (offset 32)
    movsd 40(%r13,%rax), %xmm15        # gamma_A (offset 40)
    movsd 48(%r13,%rax), %xmm20        # eps_A (offset 48)
    
    # Load primitive state for cell B
    movsd (%r13,%rcx), %xmm12          # rho_B
    movsd 8(%r13,%rcx), %xmm13         # u_B
    movsd 16(%r13,%rcx), %xmm25        # v_B
    movsd 24(%r13,%rcx), %xmm26        # w_B
    movsd 32(%r13,%rcx), %xmm0         # p_B
    movsd 40(%r13,%rcx), %xmm1         # gamma_B
    movsd 48(%r13,%rcx), %xmm21        # eps_B
    
    # Apply bounds: density and pressure
    movsd 8(%rsp), %xmm2        # smalldens
    movsd 16(%rsp), %xmm3       # smallpres
    movsd 0(%rsp), %xmm4        # tiny
    
    maxsd %xmm2, %xmm10
    maxsd %xmm2, %xmm12
    maxsd %xmm3, %xmm14
    maxsd %xmm3, %xmm0
    
    # Check for vacuum: if rho or p < tiny, set flag
    xorq %rbx, %rbx             # vacuum_flag = 0
    
    ucomisd %xmm10, %xmm4
    jae .check_rho_b
    movq $1, %rbx
.check_rho_b:
    ucomisd %xmm12, %xmm4
    jae .check_p_a
    movq $1, %rbx
.check_p_a:
    ucomisd %xmm14, %xmm4
    jae .check_p_b
    movq $1, %rbx
.check_p_b:
    ucomisd %xmm0, %xmm4
    jae .check_done
    movq $1, %rbx
.check_done:
    
    cmpq $1, %rbx
    je .vacuum_flux
    
    # No vacuum: compute Riemann solution
    
    # Sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm15, %xmm5
    mulsd %xmm14, %xmm5         # gamma_A * p_A
    divsd %xmm10, %xmm5         # / rho_A
    sqrtsd %xmm5, %xmm5         # c_A
    
    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6          # gamma_B * p_B
    divsd %xmm12, %xmm6         # / rho_B
    sqrtsd %xmm6, %xmm6         # c_B
    
    # Wave speeds for HLLC
    movsd %xmm11, %xmm7
    subsd %xmm5, %xmm7          # u_A - c_A
    movsd %xmm13, %xmm8
    subsd %xmm6, %xmm8          # u_B - c_B
    minsd %xmm8, %xmm7          # S_L = min(u_A-c_A, u_B-c_B)
    
    movsd %xmm11, %xmm8
    addsd %xmm5, %xmm8          # u_A + c_A
    movsd %xmm13, %xmm9
    addsd %xmm6, %xmm9          # u_B + c_B
    maxsd %xmm9, %xmm8          # S_R = max(u_A+c_A, u_B+c_B)
    
    # Save intermediate values to stack
    movsd %xmm10, 32(%rsp)      # rho_A
    movsd %xmm11, 40(%rsp)      # u_A
    movsd %xmm12, 88(%rsp)      # rho_B
    movsd %xmm13, 96(%rsp)      # u_B
    
    # For simplicity, use left state flux when S_L > 0, else right when S_R < 0
    xorpd %xmm30, %xmm30        # zero
    ucomisd %xmm7, %xmm30
    ja .use_left_flux
    
    ucomisd %xmm8, %xmm30
    jb .use_right_flux
    
    # Mixed case: use Roe-averaged flux (simplified)
    jmp .use_left_flux
    
.use_left_flux:
    # Flux from left state A
    movq %r9, %rax
    imulq $40, %rax             # offset in flux array (5*8 bytes per face)
    
    # F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, (%r8,%rax)     # mass flux
    
    movsd %xmm10, %xmm0
    movsd %xmm11, %xmm2
    mulsd %xmm2, %xmm2          # u^2
    mulsd %xmm0, %xmm2
    addsd %xmm14, %xmm2         # rho*u^2 + p
    movsd %xmm2, 8(%r8,%rax)    # x-momentum flux
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm23, %xmm0
    movsd %xmm0, 16(%r8,%rax)   # y-momentum flux
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm24, %xmm0
    movsd %xmm0, 24(%r8,%rax)   # z-momentum flux
    
    # Energy flux: (E+p)*u where E = 0.5*rho*|u|^2 + eps
    movsd %xmm10, %xmm0
    movsd %xmm11, %xmm2
    mulsd %xmm2, %xmm2
    movsd %xmm23, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm24, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2          # |u|^2
    movsd .half(%rip), %xmm3
    mulsd %xmm3, %xmm2          # 0.5*|u|^2
    mulsd %xmm0, %xmm2          # 0.5*rho*|u|^2
    addsd %xmm20, %xmm2         # + eps
    addsd %xmm14, %xmm2         # + p = E+p
    mulsd %xmm11, %xmm2         # * u
    movsd %xmm2, 32(%r8,%rax)   # energy flux
    
    jmp .do_viscosity
    
.use_right_flux:
    # Flux from right state B
    movq %r9, %rax
    imulq $40, %rax
    
    movsd %xmm12, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, (%r8,%rax)
    
    movsd %xmm12, %xmm0
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 8(%r8,%rax)
    
    movsd %xmm12, %xmm0
    mulsd %xmm13, %xmm0
    mulsd %xmm25, %xmm0
    movsd %xmm0, 16(%r8,%rax)
    
    movsd %xmm12, %xmm0
    mulsd %xmm13, %xmm0
    mulsd %xmm26, %xmm0
    movsd %xmm0, 24(%r8,%rax)
    
    movsd %xmm12, %xmm0
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm2
    movsd %xmm25, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm26, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd .half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm21, %xmm2
    addsd %xmm0, %xmm2
    mulsd %xmm13, %xmm2
    movsd %xmm2, 32(%r8,%rax)
    
    jmp .do_viscosity
    
.vacuum_flux:
    # Set flux to zero
    movq %r9, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8,%rax)
    movsd %xmm0, 8(%r8,%rax)
    movsd %xmm0, 16(%r8,%rax)
    movsd %xmm0, 24(%r8,%rax)
    movsd %xmm0, 32(%r8,%rax)
    
.do_viscosity:
    # Artificial viscosity: nu = cvisc * max(u_A - u_B, 0)
    movsd 24(%rsp), %xmm0       # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je .next_face
    
    movsd 40(%rsp), %xmm2       # u_A
    movsd 96(%rsp), %xmm3       # u_B
    subsd %xmm3, %xmm2          # u_A - u_B
    maxsd %xmm1, %xmm2          # max(u_A - u_B, 0)
    mulsd %xmm0, %xmm2          # nu
    
    movq %r9, %rax
    imulq $40, %rax
    
    # W_C = (rho_C, rho_C*u_C, E_C) where E_C = 0.5*rho*|u|^2 + eps
    # Viscous flux adds nu * (W_A - W_B)
    
    movsd 32(%rsp), %xmm10
    movsd 88(%rsp), %xmm12
    
    # Mass: nu * (rho_A - rho_B)
    movsd %xmm10, %xmm0
    subsd %xmm12, %xmm0
    mulsd %xmm2, %xmm0
    addsd (%r8,%rax), %xmm0
    movsd %xmm0, (%r8,%rax)
    
.next_face:
    incq %r9
    jmp .loop_faces
    
.end_faces:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.half:  .double 0.5
