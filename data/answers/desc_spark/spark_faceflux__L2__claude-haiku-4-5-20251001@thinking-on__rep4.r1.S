.section .rodata
.align 8
half_val: .double 0.5

.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp
    
    # Save arguments
    movq %rdi, %r12        # n
    movq %rsi, %r13        # q
    movq %rdx, %r14        # shock
    movq %r8, %r15         # flux
    movq %rcx, %rbx        # hybrid
    
    # Save XMM arguments on stack
    movsd %xmm0, 0(%rsp)   # tiny
    movsd %xmm1, 8(%rsp)   # smalldens
    movsd %xmm2, 16(%rsp)  # smallpres
    movsd %xmm3, 24(%rsp)  # cvisc
    
    xorq %r9, %r9          # face counter f = 0
    
.face_loop:
    cmpq %r12, %r9
    jg .face_loop_end
    
    # Cell A = f-1, Cell B = f
    movq %r9, %rax
    subq $1, %rax          # A = f - 1
    movq %r9, %r10         # B = f
    
    # Load cell A (index rax, offset (rax+4)*56)
    movq %rax, %rcx
    addq $4, %rcx
    imulq $56, %rcx        # 7 doubles * 8 bytes each
    
    movsd (%r13,%rcx), %xmm4        # rho_A
    movsd 8(%r13,%rcx), %xmm5       # u_A  
    movsd 16(%r13,%rcx), %xmm6      # v_A
    movsd 24(%r13,%rcx), %xmm7      # w_A
    movsd 32(%r13,%rcx), %xmm8      # p_A
    movsd 40(%r13,%rcx), %xmm9      # gamma_A
    movsd 48(%r13,%rcx), %xmm10     # eps_A
    
    # Load cell B
    movq %r10, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    
    movsd (%r13,%rcx), %xmm11       # rho_B
    movsd 8(%r13,%rcx), %xmm12      # u_B
    movsd 16(%r13,%rcx), %xmm13     # v_B
    movsd 24(%r13,%rcx), %xmm14     # w_B
    movsd 32(%r13,%rcx), %xmm15     # p_B
    movsd 40(%r13,%rcx), %xmm0      # gamma_B
    movsd %xmm0, 40(%rsp)           # save gamma_B
    movsd 48(%r13,%rcx), %xmm0      # eps_B
    movsd %xmm0, 32(%rsp)           # save eps_B
    
    # Check if tiny condition triggers
    movsd 0(%rsp), %xmm0            # tiny
    xorpd %xmm1, %xmm1              # 0.0
    
    ucomisd %xmm1, %xmm4            # compare rho_A with 0
    jbe .set_flux_zero              # if rho_A <= 0, zero flux
    
    ucomisd %xmm0, %xmm4            # compare rho_A with tiny
    jb .set_flux_zero               # if rho_A < tiny, zero flux
    
    ucomisd %xmm1, %xmm11           # compare rho_B with 0
    jbe .set_flux_zero
    
    ucomisd %xmm0, %xmm11           # compare rho_B with tiny
    jb .set_flux_zero
    
    ucomisd %xmm1, %xmm8            # compare p_A with 0
    jbe .set_flux_zero
    
    ucomisd %xmm0, %xmm8            # compare p_A with tiny
    jb .set_flux_zero
    
    ucomisd %xmm1, %xmm15           # compare p_B with 0
    jbe .set_flux_zero
    
    ucomisd %xmm0, %xmm15           # compare p_B with tiny
    jb .set_flux_zero
    
    # All checks passed, compute Riemann flux
    
    # Compute sound speeds
    # c_L^2 = gamma_L * p_L / rho_L
    movsd %xmm8, %xmm0              # p_A
    mulsd %xmm9, %xmm0              # p_A * gamma_A
    divsd %xmm4, %xmm0              # / rho_A
    sqrtsd %xmm0, %xmm0             # c_L
    
    # c_R^2 = gamma_R * p_R / rho_R
    movsd %xmm15, %xmm1             # p_B
    movsd 40(%rsp), %xmm2           # gamma_B
    mulsd %xmm2, %xmm1              # p_B * gamma_B
    divsd %xmm11, %xmm1             # / rho_B
    sqrtsd %xmm1, %xmm1             # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm5, %xmm2
    subsd %xmm0, %xmm2              # u_A - c_L
    movsd %xmm12, %xmm3
    subsd %xmm1, %xmm3              # u_B - c_R
    minsd %xmm3, %xmm2              # min
    movsd %xmm2, 48(%rsp)           # save S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)  
    movsd %xmm5, %xmm2
    addsd %xmm0, %xmm2              # u_A + c_L
    movsd %xmm12, %xmm3
    addsd %xmm1, %xmm3              # u_B + c_R
    maxsd %xmm3, %xmm2              # max
    movsd %xmm2, 56(%rsp)           # save S_R
    
    # Check which state to use
    movsd 48(%rsp), %xmm0           # S_L
    xorpd %xmm1, %xmm1              # 0.0
    
    ucomisd %xmm1, %xmm0            # S_L >= 0?
    jae .use_left_state
    
    # Otherwise use right state
    jmp .use_right_state
    
.use_left_state:
    # F = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    # where E = 0.5*rho*|u|^2 + eps
    
    movq %r9, %rcx
    imulq $40, %rcx              # 5 doubles * 8 bytes
    addq %r15, %rcx              # flux address
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0           # rho_A * u_A
    movsd %xmm0, (%rcx)          # flux[0]
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1           # rho*u^2 + p
    movsd %xmm1, 8(%rcx)         # flux[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1           # rho*u*v
    movsd %xmm1, 16(%rcx)        # flux[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1           # rho*u*w
    movsd %xmm1, 24(%rcx)        # flux[3]
    
    # E = 0.5*rho*|u|^2 + eps
    movsd %xmm5, %xmm2
    mulsd %xmm5, %xmm2           # u^2
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm2           # u^2 + v^2
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm2           # |u|^2
    movsd half_val(%rip), %xmm1
    mulsd %xmm1, %xmm2           # 0.5*|u|^2
    mulsd %xmm4, %xmm2           # rho*0.5*|u|^2
    addsd %xmm10, %xmm2          # +eps = E
    addsd %xmm8, %xmm2           # E+p
    mulsd %xmm5, %xmm2           # (E+p)*u
    movsd %xmm2, 32(%rcx)        # flux[4]
    
    jmp .face_loop_continue
    
.use_right_state:
    # Similar but using right state
    movq %r9, %rcx
    imulq $40, %rcx
    addq %r15, %rcx
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0          # rho_B * u_B
    movsd %xmm0, (%rcx)          # flux[0]
    
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, 8(%rcx)         # flux[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, 16(%rcx)        # flux[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, 24(%rcx)        # flux[3]
    
    movsd %xmm12, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm2
    movsd half_val(%rip), %xmm1
    mulsd %xmm1, %xmm2
    mulsd %xmm11, %xmm2
    movsd 32(%rsp), %xmm1        # eps_B
    addsd %xmm1, %xmm2
    addsd %xmm15, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm2, 32(%rcx)        # flux[4]
    
    jmp .face_loop_continue
    
.set_flux_zero:
    xorpd %xmm0, %xmm0
    movq %r9, %rcx
    imulq $40, %rcx
    addq %r15, %rcx
    
    movsd %xmm0, (%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    
.face_loop_continue:
    incq %r9
    jmp .face_loop
    
.face_loop_end:
    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
