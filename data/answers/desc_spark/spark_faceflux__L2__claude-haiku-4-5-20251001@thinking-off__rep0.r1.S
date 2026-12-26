.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # rsi = q (const double *)
    # rdx = shock (const long *)
    # rcx = hybrid (long)
    # r8 = flux (double *) - passed on stack in some cases
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r9 = flux pointer (6th integer arg)
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q pointer
    mov %rdx, %r14              # shock pointer
    mov %rcx, %rbx              # hybrid flag
    
    # Get flux pointer from r9 (6th integer parameter)
    mov %r9, %r15               # flux pointer
    
    # Save floating point parameters to stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    xor %r8, %r8                # face counter f
    
.main_loop:
    cmp %r12, %r8
    jg .main_done
    
    # For each face f from 0 to n
    # Process cells A=f-1 and B=f
    
    mov %r8, %r9
    sub $1, %r9                 # A = f-1
    add $4, %r9                 # offset for guard cells: index becomes A+4
    
    mov %r8, %r10
    add $4, %r10                # B = f, offset for guard cells: index becomes B+4
    
    # Load primitive states for A
    # q[7*(A+4)+v] where A+4 is the cell index
    mov %r9, %rax
    imul $7, %rax               # 7 * (A+4)
    imul $8, %rax               # 7 * (A+4) * 8 bytes
    add %r13, %rax              # address of q[7*(A+4)]
    
    movsd 0(%rax), %xmm4        # rho_A
    movsd 8(%rax), %xmm5        # u_A
    movsd 16(%rax), %xmm6       # v_A
    movsd 24(%rax), %xmm7       # w_A
    movsd 32(%rax), %xmm8       # p_A
    movsd 40(%rax), %xmm9       # gamma_A
    movsd 48(%rax), %xmm10      # eps_A
    
    # Load primitive states for B
    mov %r10, %rax
    imul $7, %rax               # 7 * (B+4)
    imul $8, %rax               # 7 * (B+4) * 8 bytes
    add %r13, %rax              # address of q[7*(B+4)]
    
    movsd 0(%rax), %xmm11       # rho_B
    movsd 8(%rax), %xmm12       # u_B
    movsd 16(%rax), %xmm13      # v_B
    movsd 24(%rax), %xmm14      # w_B
    movsd 32(%rax), %xmm15      # p_B
    
    # For now, compute basic flux as zero (placeholder for full Riemann solver)
    mov %r8, %r11
    imul $5, %r11               # 5 components per face
    imul $8, %r11               # 8 bytes per double
    add %r15, %r11              # address of flux[5*f]
    
    # Initialize face flux to zero
    movsd -8(%rbp), %xmm0       # load tiny
    xorpd %xmm1, %xmm1          # zero
    
    movsd %xmm1, 0(%r11)        # flux[5*f+0] = 0
    movsd %xmm1, 8(%r11)        # flux[5*f+1] = 0
    movsd %xmm1, 16(%r11)       # flux[5*f+2] = 0
    movsd %xmm1, 24(%r11)       # flux[5*f+3] = 0
    movsd %xmm1, 32(%r11)       # flux[5*f+4] = 0
    
    # Check for trivial cases (rho or p too small)
    movsd -8(%rbp), %xmm2       # load tiny
    
    # rho check for A
    ucomisd %xmm2, %xmm4
    ja .rho_a_ok
    jmp .next_face
    
.rho_a_ok:
    # rho check for B
    ucomisd %xmm2, %xmm11
    ja .rho_b_ok
    jmp .next_face
    
.rho_b_ok:
    # p check for A
    ucomisd %xmm2, %xmm8
    ja .p_a_ok
    jmp .next_face
    
.p_a_ok:
    # p check for B
    ucomisd %xmm2, %xmm15
    ja .p_b_ok
    jmp .next_face
    
.p_b_ok:
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm9, %xmm0         # gamma_A
    mulsd %xmm8, %xmm0         # gamma_A * p_A
    divsd %xmm4, %xmm0         # gamma_A * p_A / rho_A
    sqrtsd %xmm0, %xmm0        # c_A
    
    # Similar for B
    movsd %xmm15, %xmm1        # p_B
    mov %r10, %rax
    imul $7, %rax
    imul $8, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm2      # gamma_B
    mulsd %xmm1, %xmm2         # gamma_B * p_B
    divsd %xmm11, %xmm2        # gamma_B * p_B / rho_B
    sqrtsd %xmm2, %xmm2        # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd %xmm5, %xmm3         # u_A
    subsd %xmm0, %xmm3         # u_A - c_A
    movsd %xmm12, %xmm1        # u_B
    subsd %xmm2, %xmm1         # u_B - c_B
    comisd %xmm1, %xmm3
    jbe .use_u_a_c_a
    movsd %xmm1, %xmm3
.use_u_a_c_a:
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd %xmm5, %xmm1         # u_A
    addsd %xmm0, %xmm1         # u_A + c_A
    movsd %xmm12, %xmm0        # u_B
    addsd %xmm2, %xmm0         # u_B + c_B
    comisd %xmm0, %xmm1
    jae .use_u_a_c_a_2
    movsd %xmm0, %xmm1
.use_u_a_c_a_2:
    
    # S_L in %xmm3, S_R in %xmm1
    # For now, compute F_L (flux from left state)
    # F = (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E + p)*u)
    
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm4, %xmm0         # rho_A * u_A
    movsd %xmm0, 0(%r11)       # flux[5*f+0] = rho_A * u_A
    
    # rho*u*u + p
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm5, %xmm0         # u_A^2
    mulsd %xmm4, %xmm0         # rho_A * u_A^2
    addsd %xmm8, %xmm0         # rho_A * u_A^2 + p_A
    movsd %xmm0, 8(%r11)       # flux[5*f+1]
    
    # rho*u*v
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm6, %xmm0         # u_A * v_A
    mulsd %xmm4, %xmm0         # rho_A * u_A * v_A
    movsd %xmm0, 16(%r11)      # flux[5*f+2]
    
    # rho*u*w
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm7, %xmm0         # u_A * w_A
    mulsd %xmm4, %xmm0         # rho_A * u_A * w_A
    movsd %xmm0, 24(%r11)      # flux[5*f+3]
    
    # (E + p)*u where E = rho*(1/2*u^2 + v^2 + w^2) + eps
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm5, %xmm0         # u_A^2
    movsd %xmm6, %xmm2         # v_A
    mulsd %xmm6, %xmm2         # v_A^2
    addsd %xmm2, %xmm0         # u_A^2 + v_A^2
    movsd %xmm7, %xmm2         # w_A
    mulsd %xmm7, %xmm2         # w_A^2
    addsd %xmm2, %xmm0         # u_A^2 + v_A^2 + w_A^2
    mulsd .LC1(%rip), %xmm0    # 0.5 * (u_A^2 + v_A^2 + w_A^2)
    addsd %xmm10, %xmm0        # 0.5*|u_A|^2 + eps_A
    mulsd %xmm4, %xmm0         # rho_A * (0.5*|u_A|^2 + eps_A) = E_A
    addsd %xmm8, %xmm0         # E_A + p_A
    mulsd %xmm5, %xmm0         # (E_A + p_A) * u_A
    movsd %xmm0, 32(%r11)      # flux[5*f+4]
    
.next_face:
    inc %r8
    jmp .main_loop
    
.main_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC1: .double 0.5
