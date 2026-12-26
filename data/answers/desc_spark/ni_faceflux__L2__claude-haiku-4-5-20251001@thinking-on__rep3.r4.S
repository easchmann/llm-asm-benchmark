.globl ni_faceflux
ni_faceflux:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q (pointer)
    # rdx = shock (pointer)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (pointer)
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Allocate local variable space
    subq $256, %rsp
    
    # Save parameters on stack
    movq %rdi, -8(%rbp)         # n
    movq %rsi, -16(%rbp)        # q pointer
    movq %rdx, -24(%rbp)        # shock pointer
    movq %rcx, -32(%rbp)        # hybrid
    movsd %xmm0, -40(%rbp)      # tiny
    movsd %xmm1, -48(%rbp)      # smalldens
    movsd %xmm2, -56(%rbp)      # smallpres
    movsd %xmm3, -64(%rbp)      # cvisc
    movq %r8, -72(%rbp)         # flux pointer
    
    # Save constants
    movsd .LC_half(%rip), %xmm0
    movsd %xmm0, -80(%rbp)      # 0.5
    
    xorq %r8, %r8               # face counter f = 0
    
.face_loop:
    cmpq -8(%rbp), %r8          # if f > n
    jg .faces_done
    
    # Calculate cell indices: A = f-1, B = f
    movq %r8, %r9
    decq %r9                    # r9 = A index (f-1)
    movq %r8, %r10              # r10 = B index (f)
    
    # Get q pointer
    movq -16(%rbp), %r11        # r11 = q
    
    # Load cell A primitive state
    # offset = 7 * (i + 3) * 8 = 56 * (i + 3)
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax             # rax = byte offset to cell A
    
    movsd 0(%r11,%rax), %xmm0   # rho_A
    movsd 8(%r11,%rax), %xmm1   # u_A
    movsd 16(%r11,%rax), %xmm2  # v_A
    movsd 24(%r11,%rax), %xmm3  # w_A
    movsd 32(%r11,%rax), %xmm4  # p_A
    movsd 40(%r11,%rax), %xmm5  # gamma_A
    movsd 48(%r11,%rax), %xmm6  # eps_A
    
    movsd %xmm0, -88(%rbp)      # save rho_A
    movsd %xmm1, -96(%rbp)      # save u_A
    movsd %xmm2, -104(%rbp)     # save v_A
    movsd %xmm3, -112(%rbp)     # save w_A
    movsd %xmm4, -120(%rbp)     # save p_A
    movsd %xmm5, -128(%rbp)     # save gamma_A
    movsd %xmm6, -136(%rbp)     # save eps_A
    
    # Load cell B primitive state
    movq %r10, %rbx
    addq $3, %rbx
    imulq $56, %rbx             # rbx = byte offset to cell B
    
    movsd 0(%r11,%rbx), %xmm0   # rho_B
    movsd 8(%r11,%rbx), %xmm1   # u_B
    movsd 16(%r11,%rbx), %xmm2  # v_B
    movsd 24(%r11,%rbx), %xmm3  # w_B
    movsd 32(%r11,%rbx), %xmm4  # p_B
    movsd 40(%r11,%rbx), %xmm5  # gamma_B
    movsd 48(%r11,%rbx), %xmm6  # eps_B
    
    movsd %xmm0, -144(%rbp)     # save rho_B
    movsd %xmm1, -152(%rbp)     # save u_B
    movsd %xmm2, -160(%rbp)     # save v_B
    movsd %xmm3, -168(%rbp)     # save w_B
    movsd %xmm4, -176(%rbp)     # save p_B
    movsd %xmm5, -184(%rbp)     # save gamma_B
    movsd %xmm6, -192(%rbp)     # save eps_B
    
    # Apply density lower bound
    movsd -48(%rbp), %xmm7      # smalldens
    movsd -88(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -88(%rbp)
    
    movsd -144(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # Apply pressure lower bound
    movsd -56(%rbp), %xmm7      # smallpres
    movsd -120(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -120(%rbp)
    
    movsd -176(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -176(%rbp)
    
    # Check tiny condition: if rho or p is too small, zero flux
    movsd -40(%rbp), %xmm7      # tiny
    
    movsd -88(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe .zero_flux
    
    movsd -120(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe .zero_flux
    
    movsd -144(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe .zero_flux
    
    movsd -176(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe .zero_flux
    
    # Compute sound speeds and wave speeds
    # c_A^2 = gamma_A * p_A / rho_A
    movsd -128(%rbp), %xmm0     # gamma_A
    mulsd -120(%rbp), %xmm0     # * p_A
    divsd -88(%rbp), %xmm0      # / rho_A
    sqrtsd %xmm0, %xmm0         # sqrt
    movsd %xmm0, -200(%rbp)     # c_A
    
    # c_B^2 = gamma_B * p_B / rho_B
    movsd -184(%rbp), %xmm0     # gamma_B
    mulsd -176(%rbp), %xmm0     # * p_B
    divsd -144(%rbp), %xmm0     # / rho_B
    sqrtsd %xmm0, %xmm0         # sqrt
    movsd %xmm0, -208(%rbp)     # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd -96(%rbp), %xmm0      # u_A
    subsd -200(%rbp), %xmm0     # u_A - c_A
    movsd -152(%rbp), %xmm1     # u_B
    subsd -208(%rbp), %xmm1     # u_B - c_B
    minsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)     # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -96(%rbp), %xmm0      # u_A
    addsd -200(%rbp), %xmm0     # u_A + c_A
    movsd -152(%rbp), %xmm1     # u_B
    addsd -208(%rbp), %xmm1     # u_B + c_B
    maxsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)     # S_R
    
    # Use Godunov flux: choose state based on sign of u_A
    movsd -96(%rbp), %xmm0      # u_A
    xorpd %xmm1, %xmm1          # 0.0
    comisd %xmm1, %xmm0
    jbe .use_B_state
    
    # Use left state (A)
    movsd -88(%rbp), %xmm0      # rho_A
    movsd -96(%rbp), %xmm1      # u_A
    movsd -104(%rbp), %xmm2     # v_A
    movsd -112(%rbp), %xmm3     # w_A
    movsd -120(%rbp), %xmm4     # p_A
    movsd -136(%rbp), %xmm5     # eps_A
    jmp .compute_flux
    
.use_B_state:
    # Use right state (B)
    movsd -144(%rbp), %xmm0     # rho_B
    movsd -152(%rbp), %xmm1     # u_B
    movsd -160(%rbp), %xmm2     # v_B
    movsd -168(%rbp), %xmm3     # w_B
    movsd -176(%rbp), %xmm4     # p_B
    movsd -192(%rbp), %xmm5     # eps_B
    
.compute_flux:
    # xmm0=rho, xmm1=u, xmm2=v, xmm3=w, xmm4=p, xmm5=eps
    
    # Compute total energy: E = 0.5*rho*(u^2+v^2+w^2) + eps
    movsd %xmm1, %xmm6         # u
    mulsd %xmm6, %xmm6         # u^2
    movsd %xmm2, %xmm7         # v
    mulsd %xmm7, %xmm7         # v^2
    addsd %xmm7, %xmm6         # u^2 + v^2
    movsd %xmm3, %xmm7         # w
    mulsd %xmm7, %xmm7         # w^2
    addsd %xmm7, %xmm6         # u^2 + v^2 + w^2
    
    movsd -80(%rbp), %xmm7     # 0.5
    mulsd %xmm7, %xmm6         # 0.5 * (u^2 + v^2 + w^2)
    mulsd %xmm0, %xmm6         # rho * 0.5 * (u^2 + v^2 + w^2)
    addsd %xmm5, %xmm6         # E = ... + eps
    
    # Compute flux components
    # F[0] = rho * u
    movsd %xmm0, %xmm7         # rho
    mulsd %xmm1, %xmm7         # rho * u
    
    # F[1] = rho * u^2 + p
    movsd %xmm0, %xmm8         # rho
    movsd %xmm1, %xmm9         # u
    mulsd %xmm9, %xmm9         # u^2
    mulsd %xmm8, %xmm9         # rho * u^2
    addsd %xmm4, %xmm9         # rho * u^2 + p
    
    # F[2] = rho * u * v
    movsd %xmm0, %xmm10        # rho
    movsd %xmm1, %xmm11        # u
    mulsd %xmm2, %xmm11        # u * v
    mulsd %xmm10, %xmm11       # rho * u * v
    
    # F[3] = rho * u * w
    movsd %xmm0, %xmm12        # rho
    movsd %xmm1, %xmm13        # u
    mulsd %xmm3, %xmm13        # u * w
    mulsd %xmm12, %xmm13       # rho * u * w
    
    # F[4] = (E + p) * u
    movsd %xmm6, %xmm14        # E
    addsd %xmm4, %xmm14        # E + p
    movsd %xmm1, %xmm15        # u
    mulsd %xmm15, %xmm14       # (E + p) * u
    
    # Write flux to output array
    movq -72(%rbp), %r11        # flux pointer
    movq %r8, %rcx
    imulq $40, %rcx             # 5 * 8 * f
    
    movsd %xmm7, 0(%r11,%rcx)   # flux[5*f + 0]
    movsd %xmm9, 8(%r11,%rcx)   # flux[5*f + 1]
    movsd %xmm11, 16(%r11,%rcx) # flux[5*f + 2]
    movsd %xmm13, 24(%r11,%rcx) # flux[5*f + 3]
    movsd %xmm14, 32(%r11,%rcx) # flux[5*f + 4]
    
    incq %r8
    jmp .face_loop
    
.zero_flux:
    # Write zero flux to output
    movq -72(%rbp), %r11        # flux pointer
    movq %r8, %rcx
    imulq $40, %rcx             # 5 * 8 * f
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11,%rcx)
    movsd %xmm0, 8(%r11,%rcx)
    movsd %xmm0, 16(%r11,%rcx)
    movsd %xmm0, 24(%r11,%rcx)
    movsd %xmm0, 32(%r11,%rcx)
    
    incq %r8
    jmp .face_loop
    
.faces_done:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .data
.align 8
.LC_half:
    .double 0.5
