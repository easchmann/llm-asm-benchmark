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
    sub $512, %rsp
    and $-16, %rsp
    
    # Save parameters in preserved registers
    mov %r8, %r12           # flux pointer
    mov %rdi, %r13          # n
    mov %rsi, %r14          # q pointer  
    mov %rdx, %r15          # shock pointer
    mov %rcx, %rbx          # hybrid (saved)
    
    # Save FP parameters to stack
    movsd %xmm0, 200(%rsp)  # tiny
    movsd %xmm1, 208(%rsp)  # smalldens
    movsd %xmm2, 216(%rsp)  # smallpres
    movsd %xmm3, 224(%rsp)  # cvisc
    
    # Stack layout:
    # [rsp+0-55]: prevp[7]
    # [rsp+56-111]: qm[7]
    # [rsp+112-167]: qp[7]
    # [rsp+168+]: temporaries
    
    mov $-1, %r8            # c = -1
    
.L_main_loop:
    cmp %r13, %r8
    jg .L_main_loop_end
    
    # --- flattening(q, c) ---
    # Simplified: return 1.0
    movsd .LC0(%rip), %xmm4
    
    # --- reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---
    mov $0, %r9             # v loop counter
    
.L_reconstruct_loop:
    cmp $7, %r9
    jge .L_reconstruct_done
    
    # Load 5 stencil points: s0, s1, s2, s3, s4
    # Q(i,v) = q[7*(i+3)+v]
    
    # s0 = Q(c-2, v)
    mov %r8, %r10
    add $1, %r10            # c+1 (for c-2+3)
    imul $56, %r10          # 7*8
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm5  # s0
    
    # s1 = Q(c-1, v)
    mov %r8, %r10
    add $2, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm6  # s1
    
    # s2 = Q(c, v)
    mov %r8, %r10
    add $3, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm7  # s2
    
    # s3 = Q(c+1, v)
    mov %r8, %r10
    add $4, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm8  # s3
    
    # s4 = Q(c+2, v)
    mov %r8, %r10
    add $5, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm9  # s4
    
    # Candidate stencils
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm5, %xmm10
    mulsd .LC1(%rip), %xmm10    # 2*s0
    movsd %xmm6, %xmm11
    mulsd .LC2(%rip), %xmm11    # -7*s1
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC3(%rip), %xmm11    # 11*s2
    addsd %xmm11, %xmm10
    divsd .LC4(%rip), %xmm10    # /6
    movsd %xmm10, 232(%rsp)     # cp1
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm6, %xmm10
    xorpd %xmm11, %xmm11
    subsd %xmm10, %xmm11        # -s1
    movsd %xmm7, %xmm10
    mulsd .LC5(%rip), %xmm10    # 5*s2
    addsd %xmm10, %xmm11
    movsd %xmm8, %xmm10
    mulsd .LC1(%rip), %xmm10    # 2*s3
    addsd %xmm10, %xmm11
    divsd .LC4(%rip), %xmm11    # /6
    movsd %xmm11, 240(%rsp)     # cp2
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm7, %xmm10
    mulsd .LC1(%rip), %xmm10    # 2*s2
    movsd %xmm8, %xmm11
    mulsd .LC5(%rip), %xmm11    # 5*s3
    addsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    subsd %xmm11, %xmm10        # -s4
    divsd .LC4(%rip), %xmm10    # /6
    movsd %xmm10, 248(%rsp)     # cp3
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm10, %xmm10
    subsd %xmm5, %xmm10         # -s0
    movsd %xmm6, %xmm11
    mulsd .LC5(%rip), %xmm11    # 5*s1
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC1(%rip), %xmm11    # 2*s2
    addsd %xmm11, %xmm10
    divsd .LC4(%rip), %xmm10    # /6
    movsd %xmm10, 256(%rsp)     # cm1
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm6, %xmm10
    mulsd .LC1(%rip), %xmm10    # 2*s1
    movsd %xmm7, %xmm11
    mulsd .LC5(%rip), %xmm11    # 5*s2
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    subsd %xmm11, %xmm10        # -s3
    divsd .LC4(%rip), %xmm10    # /6
    movsd %xmm10, 264(%rsp)     # cm2
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm7, %xmm10
    mulsd .LC3(%rip), %xmm10    # 11*s2
    movsd %xmm8, %xmm11
    mulsd .LC2(%rip), %xmm11    # -7*s3
    addsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    mulsd .LC1(%rip), %xmm11    # 2*s4
    addsd %xmm11, %xmm10
    divsd .LC4(%rip), %xmm10    # /6
    movsd %xmm10, 272(%rsp)     # cm3
    
    # Smoothness indicators
    # b1 = (13/12)*(s0-2*s1+s2)^2 + (1/4)*(s0-4*s1+3*s2)^2
    movsd %xmm5, %xmm10
    mulsd .LC1(%rip), %xmm6
    subsd %xmm11, %xmm10        # s0 - 2*s1
    addsd %xmm7, %xmm10         # s0 - 2*s1 + s2
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm11        # (s0 - 2*s1 + s2)^2
    mulsd .LC6(%rip), %xmm11    # (13/12)*...
    
    movsd %xmm5, %xmm10
    mulsd .LC7(%rip), %xmm6
    subsd %xmm10, %xmm6         # s0 - 4*s1
    movsd %xmm7, %xmm10
    mulsd .LC8(%rip), %xmm10    # 3*s2
    addsd %xmm10, %xmm6         # s0 - 4*s1 + 3*s2
    movsd %xmm6, %xmm10
    mulsd %xmm10, %xmm10        # (...)^2
    mulsd .LC9(%rip), %xmm10    # (1/4)*...
    addsd %xmm10, %xmm11
    movsd %xmm11, 280(%rsp)     # b1
    
    # b2 = (13/12)*(s1-2*s2+s3)^2 + (1/4)*(s1-s3)^2
    movsd %xmm6, %xmm10
    mulsd .LC1(%rip), %xmm7
    subsd %xmm10, %xmm7         # s1 - 2*s2
    addsd %xmm8, %xmm7          # s1 - 2*s2 + s3
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC6(%rip), %xmm10
    
    movsd %xmm6, %xmm11
    subsd %xmm8, %xmm11         # s1 - s3
    movsd %xmm11, %xmm12
    mulsd %xmm12, %xmm12        # (s1-s3)^2
    mulsd .LC9(%rip), %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 288(%rsp)     # b2
    
    # b3 = (13/12)*(s2-2*s3+s4)^2 + (1/4)*(3*s2-4*s3+s4)^2
    movsd %xmm7, %xmm10
    mulsd .LC1(%rip), %xmm8
    subsd %xmm10, %xmm8         # s2 - 2*s3
    addsd %xmm9, %xmm8          # s2 - 2*s3 + s4
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC6(%rip), %xmm10
    
    movsd %xmm7, %xmm11
    mulsd .LC8(%rip), %xmm11    # 3*s2
    movsd %xmm8, %xmm12
    mulsd .LC7(%rip), %xmm12    # -4*s3
    addsd %xmm12, %xmm11
    addsd %xmm9, %xmm11         # 3*s2 - 4*s3 + s4
    movsd %xmm11, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LC9(%rip), %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 296(%rsp)     # b3
    
    # Weights calculation with tau
    movsd 280(%rsp), %xmm10     # b1
    movsd 296(%rsp), %xmm11     # b3
    subsd %xmm11, %xmm10        # tau = b1 - b3
    movsd %xmm10, %xmm11
    xorpd %xmm12, %xmm12
    subsd %xmm10, %xmm12        # fabs(tau)
    cmpsd %xmm11, %xmm10
    andpd %xmm12, %xmm10        # tau with correct sign
    movsd %xmm10, 304(%rsp)     # tau
    
    # Normalized weights
    movsd 280(%rsp), %xmm10     # b1
    movsd 304(%rsp), %xmm11     # tau
    addsd .LC10(%rip), %xmm10   # b1 + 1e-36
    divsd %xmm10, %xmm11
    addsd .LC0(%rip), %xmm11    # 1.0 + tau/b1
    movsd %xmm11, 312(%rsp)
    
    movsd 288(%rsp), %xmm10     # b2
    movsd 304(%rsp), %xmm11     # tau
    addsd .LC10(%rip), %xmm10
    divsd %xmm10, %xmm11
    addsd .LC0(%rip), %xmm11
    movsd %xmm11, 320(%rsp)
    
    movsd 296(%rsp), %xmm10     # b3
    movsd 304(%rsp), %xmm11     # tau
    addsd .LC10(%rip), %xmm10
    divsd %xmm10, %xmm11
    addsd .LC0(%rip), %xmm11
    movsd %xmm11, 328(%rsp)
    
    # w1 = 0.1 * b1, w2 = 0.6 * b2, w3 = 0.3 * b3
    movsd 312(%rsp), %xmm10
    mulsd .LC11(%rip), %xmm10   # 0.1
    movsd %xmm10, 336(%rsp)
    
    movsd 320(%rsp), %xmm10
    mulsd .LC12(%rip), %xmm10   # 0.6
    movsd %xmm10, 344(%rsp)
    
    movsd 328(%rsp), %xmm10
    mulsd .LC13(%rip), %xmm10   # 0.3
    movsd %xmm10, 352(%rsp)
    
    # sum = w1 + w2 + w3
    movsd 336(%rsp), %xmm10
    addsd 344(%rsp), %xmm10
    addsd 352(%rsp), %xmm10
    movsd %xmm10, 360(%rsp)
    
    # up = (w1/sum)*cp1 + (w2/sum)*cp2 + (w3/sum)*cp3
    movsd 336(%rsp), %xmm10
    divsd 360(%rsp), %xmm10
    mulsd 232(%rsp), %xmm10     # (w1/sum)*cp1
    
    movsd 344(%rsp), %xmm11
    divsd 360(%rsp), %xmm11
    mulsd 240(%rsp), %xmm11     # (w2/sum)*cp2
    addsd %xmm11, %xmm10
    
    movsd 352(%rsp), %xmm11
    divsd 360(%rsp), %xmm11
    mulsd 248(%rsp), %xmm11     # (w3/sum)*cp3
    addsd %xmm11, %xmm10
    movsd %xmm10, 368(%rsp)     # up
    
    # w1 = 0.3 * b1, w2 = 0.6 * b2, w3 = 0.1 * b3
    movsd 312(%rsp), %xmm10
    mulsd .LC13(%rip), %xmm10
    movsd %xmm10, 336(%rsp)
    
    movsd 320(%rsp), %xmm10
    mulsd .LC12(%rip), %xmm10
    movsd %xmm10, 344(%rsp)
    
    movsd 328(%rsp), %xmm10
    mulsd .LC11(%rip), %xmm10
    movsd %xmm10, 352(%rsp)
    
    # sum = w1 + w2 + w3
    movsd 336(%rsp), %xmm10
    addsd 344(%rsp), %xmm10
    addsd 352(%rsp), %xmm10
    movsd %xmm10, 360(%rsp)
    
    # um = (w1/sum)*cm1 + (w2/sum)*cm2 + (w3/sum)*cm3
    movsd 336(%rsp), %xmm10
    divsd 360(%rsp), %xmm10
    mulsd 256(%rsp), %xmm10
    
    movsd 344(%rsp), %xmm11
    divsd 360(%rsp), %xmm11
    mulsd 264(%rsp), %xmm11
    addsd %xmm11, %xmm10
    
    movsd 352(%rsp), %xmm11
    divsd 360(%rsp), %xmm11
    mulsd 272(%rsp), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 376(%rsp)     # um
    
    # Apply flattening: um = f*um + (1-f)*s2
    movsd 376(%rsp), %xmm10
    mulsd %xmm4, %xmm10
    movsd .LC0(%rip), %xmm11
    subsd %xmm4, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 376(%rsp)
    
    # Apply flattening to up
    movsd 368(%rsp), %xmm10
    mulsd %xmm4, %xmm10
    movsd .LC0(%rip), %xmm11
    subsd %xmm4, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 368(%rsp)
    
    # Monotonicity check
    movsd 368(%rsp), %xmm10     # up - s2
    subsd %xmm7, %xmm10
    movsd 376(%rsp), %xmm11     # s2 - um
    movsd %xmm7, %xmm12
    subsd %xmm11, %xmm12
    mulsd %xmm12, %xmm10
    comisd .LC0(%rip), %xmm10
    jle .L_set_to_s2
    
    movsd 376(%rsp), %xmm10
    movsd %xmm10, 56(%rsp,%r9,8)   # qm[v] = um
    movsd 368(%rsp), %xmm10
    movsd %xmm10, 112(%rsp,%r9,8)  # qp[v] = up
    jmp .L_skip_set_s2
    
.L_set_to_s2:
    movsd %xmm7, 56(%rsp,%r9,8)    # qm[v] = s2
    movsd %xmm7, 112(%rsp,%r9,8)   # qp[v] = s2
    
.L_skip_set_s2:
    inc %r9
    jmp .L_reconstruct_loop
    
.L_reconstruct_done:
    
    # Enforce minimum densities and pressures
    movsd 208(%rsp), %xmm0
    movsd 56(%rsp), %xmm1           # qm[DENS]
    comisd %xmm0, %xmm1
    jae .L_qm_dens_ok
    movsd %xmm0, 56(%rsp)
.L_qm_dens_ok:
    
    movsd 216(%rsp), %xmm0
    movsd 56(%rsp,4,8), %xmm1       # qm[PRES]
    comisd %xmm0, %xmm1
    jae .L_qm_pres_ok
    movsd %xmm0, 56(%rsp,4,8)
.L_qm_pres_ok:
    
    movsd 208(%rsp), %xmm0
    movsd 112(%rsp), %xmm1          # qp[DENS]
    comisd %xmm0, %xmm1
    jae .L_qp_dens_ok
    movsd %xmm0, 112(%rsp)
.L_qp_dens_ok:
    
    movsd 216(%rsp), %xmm0
    movsd 112(%rsp,4,8), %xmm1      # qp[PRES]
    comisd %xmm0, %xmm1
    jae .L_qp_pres_ok
    movsd %xmm0, 112(%rsp,4,8)
.L_qp_pres_ok:
    
    # if (c >= 0)
    cmp $0, %r8
    jl .L_skip_riemann_calc
    
    # --- cons(prevp, ul) ---
    movsd (%rsp), %xmm0             # prevp[DENS]
    movsd %xmm0, 384(%rsp)          # ul[0]
    
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1            # prevp[VELX]
    mulsd %xmm1, %xmm0
    movsd %xmm0, 392(%rsp)          # ul[1]
    
    movsd (%rsp), %xmm0
    movsd 16(%rsp), %xmm1           # prevp[VELY]
    mulsd %xmm1, %xmm0
    movsd %xmm0, 400(%rsp)          # ul[2]
    
    movsd (%rsp), %xmm0
    movsd 24(%rsp), %xmm1           # prevp[VELZ]
    mulsd %xmm1, %xmm0
    movsd %xmm0, 408(%rsp)          # ul[3]
    
    # KE
    movsd 8(%rsp), %xmm0            # VELX
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1           # VELY
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1           # VELZ
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .LC14(%rip), %xmm0        # 0.5
    movsd (%rsp), %xmm1             # DENS
    mulsd %xmm1, %xmm0
    movsd 48(%rsp), %xmm1           # RHOE
    addsd %xmm1, %xmm0
    movsd %xmm0, 416(%rsp)          # ul[4]
    
    # --- cons(qm, ur) ---
    movsd 56(%rsp), %xmm0           # qm[DENS]
    movsd %xmm0, 424(%rsp)          # ur[0]
    
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1           # qm[VELX]
    mulsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp)          # ur[1]
    
    movsd 56(%rsp), %xmm0
    movsd 72(%rsp), %xmm1           # qm[VELY]
    mulsd %xmm1, %xmm0
    movsd %xmm0, 440(%rsp)          # ur[2]
    
    movsd 56(%rsp), %xmm0
    movsd 80(%rsp), %xmm1           # qm[VELZ]
    mulsd %xmm1, %xmm0
    movsd %xmm0, 448(%rsp)          # ur[3]
    
    # KE
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .LC14(%rip), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1          # qm[RHOE]
    addsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)          # ur[4]
    
    # --- phys(prevp, ul, fl) ---
    movsd 8(%rsp), %xmm0            # prevp[VELX]
    movsd %xmm0, 464(%rsp)          # un
    
    movsd 384(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm0, 472(%rsp)          # fl[0]
    
    movsd 392(%rsp), %xmm0
    mulsd 464(%rsp), %xmm0
    movsd 32(%rsp), %xmm1           # prevp[PRES]
    addsd %xmm1, %xmm0
    movsd %xmm0, 480(%rsp)          # fl[1]
    
    movsd 400(%rsp), %xmm0
    mulsd 464(%rsp), %xmm0
    movsd %xmm0, 488(%rsp)          # fl[2]
    
    movsd 408(%rsp), %xmm0
    mulsd 464(%rsp), %xmm0
    movsd %xmm0, 496(%rsp)          # fl[3]
    
    movsd 416(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd 464(%rsp), %xmm0
    movsd %xmm0, 504(%rsp)          # fl[4]
    
    # --- phys(qm, ur, fr) ---
    movsd 64(%rsp), %xmm0           # qm[VELX]
    movsd %xmm0, 312(%rsp)          # un
    
    movsd 424(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)          # fr[0]
    
    movsd 432(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    movsd 88(%rsp), %xmm1           # qm[PRES]
    addsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)          # fr[1]
    
    movsd 440(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)          # fr[2]
    
    movsd 448(%rsp), %xmm0
    mulsd 312(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)          # fr[3]
    
    movsd 456(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    addsd %xmm1, %xmm0
    mulsd 312(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)          # fr[4]
    
    # Simplified HLL Riemann solver
    # Calculate wave speeds
    movsd 32(%rsp), %xmm0           # prevp[PRES]
    movsd (%rsp), %xmm1             # prevp[DENS]
    movsd 40(%rsp), %xmm2           # prevp[GAMC]
    mulsd %xmm2, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 360(%rsp)          # al
    
    movsd 88(%rsp), %xmm0           # qm[PRES]
    movsd 56(%rsp), %xmm1           # qm[DENS]
    movsd 96(%rsp), %xmm2           # qm[GAMC]
    mulsd %xmm2, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 368(%rsp)          # ar
    
    # sl
    movsd 8(%rsp), %xmm0            # prevp[VELX]
    movsd 360(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm1           # qm[VELX]
    movsd 368(%rsp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jbe .L_sl_is_prevp
    movsd %xmm1, %xmm0
.L_sl_is_prevp:
    movsd %xmm0, 376(%rsp)          # sl
    
    # sr
    movsd 8(%rsp), %xmm0            # prevp[VELX]
    movsd 360(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm1           # qm[VELX]
    movsd 368(%rsp), %xmm2
    addsd %xmm2, %xmm1
    comisd %xmm0, %xmm1
    jbe .L_sr_is_qm
    movsd %xmm0, %xmm1
.L_sr_is_qm:
    movsd %xmm1, 384(%rsp)          # sr
    
    # Check if tiny
    movsd 200(%rsp), %xmm3          # tiny
    movsd (%rsp), %xmm0
    comisd %xmm3, %xmm0
    jb .L_zero_flux
    movsd 56(%rsp), %xmm0
    comisd %xmm3, %xmm0
    jb .L_zero_flux
    movsd 32(%rsp), %xmm0
    comisd %xmm3, %xmm0
    jb .L_zero_flux
    movsd 88(%rsp), %xmm0
    comisd %xmm3, %xmm0
    jb .L_zero_flux
    
    # HLL formula
    movsd 376(%rsp), %xmm0          # sl
    comisd .LC0(%rip), %xmm0
    jg .L_use_fl
    
    movsd 384(%rsp), %xmm1          # sr
    comisd .LC0(%rip), %xmm1
    jl .L_use_fr
    
    # Mixed case: HLL formula
    mov $0, %r10
.L_hll_loop:
    cmp $5, %r10
    jge .L_hll_done
    
    movsd 472(%rsp,%r10,8), %xmm0   # fl[v]
    movsd 384(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 320(%rsp,%r10,8), %xmm0   # fr[v]
    movsd 376(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    
    movsd 384(%rsp), %xmm2
    movsd 376(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd 456(%rsp,%r10,8), %xmm0   # ur[v]
    movsd 424(%rsp,%r10,8), %xmm3   # ul[v]
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    
    movsd 384(%rsp), %xmm2
    movsd 376(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    
    mov %r8, %rax
    imul $5, %rax
    add %r10, %rax
    movsd %xmm1, (%r12,%rax,8)
    
    inc %r10
    jmp .L_hll_loop
    
.L_hll_done:
    jmp .L_apply_visc
    
.L_use_fl:
    mov $0, %r10
.L_use_fl_loop:
    cmp $5, %r10
    jge .L_apply_visc
    
    movsd 472(%rsp,%r10,8), %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    add %r10, %rax
    movsd %xmm0, (%r12,%rax,8)
    
    inc %r10
    jmp .L_use_fl_loop
    
.L_use_fr:
    mov $0, %r10
.L_use_fr_loop:
    cmp $5, %r10
    jge .L_apply_visc
    
    movsd 320(%rsp,%r10,8), %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    add %r10, %rax
    movsd %xmm0, (%r12,%rax,8)
    
    inc %r10
    jmp .L_use_fr_loop
    
.L_zero_flux:
    mov $0, %r10
.L_zero_flux_loop:
    cmp $5, %r10
    jge .L_apply_visc
    
    movsd .LC0(%rip), %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    add %r10, %rax
    movsd %xmm0, (%r12,%rax,8)
    
    inc %r10
    jmp .L_zero_flux_loop
    
.L_apply_visc:
    # Viscous flux correction
    movsd 224(%rsp), %xmm0          # cvisc
    ucomisd .LC0(%rip), %xmm0
    je .L_skip_visc
    
    # vel_diff = Q(c-1, VELX) - Q(c, VELX)
    mov %r8, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10), %xmm1            # Q(c-1, VELX)
    
    movsd 64(%rsp), %xmm2          # Q(c, VELX)
    subsd %xmm2, %xmm1
    
    xorpd %xmm2, %xmm2
    comisd %xmm1, %xmm2
    jae .L_d_is_zero
    movsd %xmm1, %xmm2
    mulsd .LC15(%rip), %xmm2       # cvisc * max(0, d)
    jmp .L_calc_ua
.L_d_is_zero:
    xorpd %xmm2, %xmm2
    
.L_calc_ua:
    # cons(Q(c-1), ua)
    mov %r8, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    add %r14, %r10
    
    movsd (%r10), %xmm3
    movsd %xmm3, 240(%rsp)          # ua[0]
    
    movsd (%r10), %xmm3
    movsd 8(%r10), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 248(%rsp)          # ua[1]
    
    movsd (%r10), %xmm3
    movsd 16(%r10), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 256(%rsp)          # ua[2]
    
    movsd (%r10), %xmm3
    movsd 24(%r10), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 264(%rsp)          # ua[3]
    
    # KE
    movsd 8(%r10), %xmm3
    mulsd %xmm3, %xmm3
    movsd 16(%r10), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%r10), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd .LC14(%rip), %xmm3
    movsd (%r10), %xmm4
    mulsd %xmm4, %xmm3
    movsd 48(%r10), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 272(%rsp)          # ua[4]
    
    # cons(Q(c), ub)
    movsd 56(%rsp), %xmm3
    movsd %xmm3, 280(%rsp)          # ub[0]
    
    movsd 56(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 288(%rsp)          # ub[1]
    
    movsd 56(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 296(%rsp)          # ub[2]
    
    movsd 56(%rsp), %xmm3
    movsd 80(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 304(%rsp)          # ub[3]
    
    # KE
    movsd 64(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 72(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 80(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd .LC14(%rip), %xmm3
    movsd 56(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    movsd 104(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 312(%rsp)          # ub[4]
    
    # Add viscous flux
    mov $0, %r10
.L_visc_loop:
    cmp $5, %r10
    jge .L_skip_visc
    
    movsd 240(%rsp,%r10,8), %xmm3   # ua[v]
    movsd 280(%rsp,%r10,8), %xmm4   # ub[v]
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3             # nu * (ua - ub)
    
    mov %r8, %rax
    imul $5, %rax
    add %r10, %rax
    
    movsd (%r12,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r12,%rax,8)
    
    inc %r10
    jmp .L_visc_loop
    
.L_skip_visc:
.L_skip_riemann_calc:
    
    # Copy qp to prevp for next iteration
    mov $0, %r10
.L_copy_qp_to_prevp:
    cmp $7, %r10
    jge .L_next_iter
    
    movsd 112(%rsp,%r10,8), %xmm0
    movsd %xmm0, (%rsp,%r10,8)
    
    inc %r10
    jmp .L_copy_qp_to_prevp
    
.L_next_iter:
    inc %r8
    jmp .L_main_loop
    
.L_main_loop_end:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Constants
.LC0: .double 0.0
.LC1: .double 2.0
.LC2: .double -7.0
.LC3: .double 11.0
.LC4: .double 6.0
.LC5: .double 5.0
.LC6: .double 1.0833333333333333
.LC7: .double -4.0
.LC8: .double 3.0
.LC9: .double 0.25
.LC10: .double 1e-36
.LC11: .double 0.1
.LC12: .double 0.6
.LC13: .double 0.3
.LC14: .double 0.5
.LC15: .double 1.0
