.text
.globl ni_faceflux

ni_faceflux:
    # Arguments:
    # %rdi = n
    # %rsi = q
    # %rdx = shock
    # %rcx = hybrid
    # %xmm0 = tiny
    # %xmm1 = smalldens
    # %xmm2 = smallpres
    # %xmm3 = cvisc
    # %r8 = flux
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $512, %rsp
    
    # Save parameters
    movq %rdi, %r12                # n
    movq %rsi, %r13                # q
    movq %rdx, %r14                # shock
    movq %r8, %r15                 # flux
    movsd %xmm0, (%rsp)            # tiny
    movsd %xmm1, 8(%rsp)           # smalldens
    movsd %xmm2, 16(%rsp)          # smallpres
    movsd %xmm3, 24(%rsp)          # cvisc
    movl %ecx, 32(%rsp)            # hybrid
    
    xorq %r9, %r9                  # face counter
    
.face_loop:
    cmpq %r12, %r9
    jge .face_loop_end
    
    # Cell index in q: cell i is at index (i+3)*7, offset 56*(i+3)
    movq $56, %rax                 # bytes per cell
    
    # Load left state (cell r9-1, which is at q + 56*(r9-1+3) = 56*(r9+2))
    movq %r9, %rbx
    addq $2, %rbx
    imulq %rax, %rbx
    addq %r13, %rbx
    
    movsd (%rbx), %xmm0            # rho_L
    movsd 8(%rbx), %xmm1           # u_L
    movsd 16(%rbx), %xmm2          # v_L
    movsd 24(%rbx), %xmm3          # w_L
    movsd 32(%rbx), %xmm4          # p_L
    movsd 40(%rbx), %xmm5          # gamma_L
    movsd 48(%rbx), %xmm6          # eps_L
    
    # Store left state
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)
    movsd %xmm3, 64(%rsp)
    movsd %xmm4, 72(%rsp)
    movsd %xmm5, 80(%rsp)
    movsd %xmm6, 88(%rsp)
    
    # Load right state (cell r9, at q + 56*(r9+3))
    movq %r9, %rbx
    addq $3, %rbx
    imulq $56, %rbx
    addq %r13, %rbx
    
    movsd (%rbx), %xmm7            # rho_R
    movsd 8(%rbx), %xmm8           # u_R
    movsd 16(%rbx), %xmm9          # v_R
    movsd 24(%rbx), %xmm10         # w_R
    movsd 32(%rbx), %xmm11         # p_R
    movsd 40(%rbx), %xmm12         # gamma_R
    movsd 48(%rbx), %xmm13         # eps_R
    
    # Store right state
    movsd %xmm7, 96(%rsp)
    movsd %xmm8, 104(%rsp)
    movsd %xmm9, 112(%rsp)
    movsd %xmm10, 120(%rsp)
    movsd %xmm11, 128(%rsp)
    movsd %xmm12, 136(%rsp)
    movsd %xmm13, 144(%rsp)
    
    # Clamp densities
    movsd 8(%rsp), %xmm14          # smalldens
    movsd 40(%rsp), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 40(%rsp)
    
    movsd 96(%rsp), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 96(%rsp)
    
    # Clamp pressures
    movsd 16(%rsp), %xmm14         # smallpres
    movsd 72(%rsp), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd 128(%rsp), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 128(%rsp)
    
    # Compute sound speeds and wave speeds
    movsd 80(%rsp), %xmm0          # gamma_L
    movsd 72(%rsp), %xmm1          # p_L
    movsd 40(%rsp), %xmm2          # rho_L
    
    mulsd %xmm1, %xmm0             # gamma_L * p_L
    divsd %xmm2, %xmm0             # a_L^2
    sqrtsd %xmm0, %xmm0            # c_L
    movsd %xmm0, 152(%rsp)
    
    movsd 136(%rsp), %xmm3         # gamma_R
    movsd 128(%rsp), %xmm4         # p_R
    movsd 96(%rsp), %xmm5          # rho_R
    
    mulsd %xmm4, %xmm3             # gamma_R * p_R
    divsd %xmm5, %xmm3             # a_R^2
    sqrtsd %xmm3, %xmm3            # c_R
    movsd %xmm3, 160(%rsp)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd 48(%rsp), %xmm6          # u_L
    movsd 152(%rsp), %xmm0
    subsd %xmm0, %xmm6             # u_L - c_L
    
    movsd 104(%rsp), %xmm7         # u_R
    movsd 160(%rsp), %xmm1
    subsd %xmm1, %xmm7             # u_R - c_R
    
    minsd %xmm7, %xmm6             # S_L
    movsd %xmm6, 168(%rsp)
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd 48(%rsp), %xmm0          # u_L
    movsd 152(%rsp), %xmm2
    addsd %xmm2, %xmm0             # u_L + c_L
    
    movsd 104(%rsp), %xmm3         # u_R
    movsd 160(%rsp), %xmm4
    addsd %xmm4, %xmm3             # u_R + c_R
    
    maxsd %xmm3, %xmm0             # S_R
    movsd %xmm0, 176(%rsp)
    
    # Select flux: S_L >= 0 -> F_L, S_R <= 0 -> F_R, else HLL
    xorpd %xmm14, %xmm14
    movsd 168(%rsp), %xmm0
    comisd %xmm0, %xmm14           # compare S_L with 0
    
    jbe .compute_F_L               # if 0 <= S_L, use F_L
    
    movsd 176(%rsp), %xmm0
    comisd %xmm14, %xmm0           # compare S_R with 0
    jbe .compute_F_R               # if S_R <= 0, use F_R
    
    # Use F_L (can enhance with HLL later)
    
.compute_F_L:
    # F_L flux from left state
    movsd 40(%rsp), %xmm0          # rho_L
    movsd 48(%rsp), %xmm1          # u_L
    movsd 72(%rsp), %xmm2          # p_L
    movsd 56(%rsp), %xmm3          # v_L
    movsd 64(%rsp), %xmm4          # w_L
    movsd 88(%rsp), %xmm5          # eps_L
    
    # mass flux = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 184(%rsp)
    
    # x-momentum = rho*u^2 + p
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm7, 192(%rsp)
    
    # y-momentum = rho*u*v
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 200(%rsp)
    
    # z-momentum = rho*u*w
    movsd %xmm0, %xmm9
    mulsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 208(%rsp)
    
    # energy = (E+p)*u, E = rho*eps + rho*u^2/2
    movsd %xmm0, %xmm10
    mulsd %xmm5, %xmm10            # rho*eps
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11           # u^2
    movsd (.half), %xmm12
    mulsd %xmm12, %xmm11           # u^2/2
    mulsd %xmm0, %xmm11            # rho*u^2/2
    addsd %xmm11, %xmm10           # E
    addsd %xmm2, %xmm10            # E+p
    mulsd %xmm1, %xmm10            # (E+p)*u
    movsd %xmm10, 216(%rsp)
    
    jmp .store_flux
    
.compute_F_R:
    # F_R flux from right state
    movsd 96(%rsp), %xmm0          # rho_R
    movsd 104(%rsp), %xmm1         # u_R
    movsd 128(%rsp), %xmm2         # p_R
    movsd 112(%rsp), %xmm3         # v_R
    movsd 120(%rsp), %xmm4         # w_R
    movsd 144(%rsp), %xmm5         # eps_R
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 184(%rsp)
    
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 200(%rsp)
    
    movsd %xmm0, %xmm9
    mulsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 208(%rsp)
    
    movsd %xmm0, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11
    movsd (.half), %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm11, %xmm10
    addsd %xmm2, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 216(%rsp)
    
.store_flux:
    # Store flux[5*face + v]
    movq %r9, %rax
    imulq $5, %rax
    
    movsd 184(%rsp), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 8(%r15, %rax, 8)
    
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 16(%r15, %rax, 8)
    
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 24(%r15, %rax, 8)
    
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 32(%r15, %rax, 8)
    
    incq %r9
    jmp .face_loop
    
.face_loop_end:
    
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.half:    .double 0.5
