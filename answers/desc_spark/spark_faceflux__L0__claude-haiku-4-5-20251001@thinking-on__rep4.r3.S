.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $2048, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movq %rcx, %r15            # hybrid
    movq %r8, %rbx             # flux
    
    # Save floating point parameters
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    
    # Stack layout:
    # -8 to -32: parameters
    # -88 to -144 (56 bytes): prevp[7]
    # -152 to -208 (56 bytes): qm[7]
    # -216 to -272 (56 bytes): qp[7]
    # -280 to -304 (24 bytes): work arrays for flattening/riemann
    
    # Initialize prevp to zeros
    pxor %xmm0, %xmm0
    movsd %xmm0, -88(%rbp)
    movsd %xmm0, -80(%rbp)
    movsd %xmm0, -72(%rbp)
    movsd %xmm0, -64(%rbp)
    movsd %xmm0, -56(%rbp)
    movsd %xmm0, -48(%rbp)
    movsd %xmm0, -40(%rbp)
    
    # Main loop: for (long c = -1; c <= n; c++)
    movq $-1, %r9              # c
    
.L_main_loop:
    cmpq %r12, %r9
    jg .L_main_loop_end
    
    # ===== FLATTENING =====
    # Compute flattening factor
    movsd .L_one(%rip), %xmm4  # Start with f = 1.0
    
    movq %r9, %r10
    subq $1, %r10              # ii = c - 1
    
.L_flatten_loop:
    cmpq %r9, %r10
    jg .L_flatten_done
    addq $1, %r10
    
    # For each ii: compute factors
    # Load pressures for derivative calculation
    # Q(i,v) = q[7*(i+4)+v], byte offset = 8*(7*(i+4)+v)
    
    movq %r10, %rax
    addq $1, %rax              # ii+1
    addq $4, %rax              # ii+5
    imulq $7, %rax
    addq $4, %rax              # PRES component
    movsd (%r13, %rax, 8), %xmm0  # Q(ii+1, PRES)
    
    movq %r10, %rax
    subq $1, %rax              # ii-1
    addq $4, %rax              # ii+3
    imulq $7, %rax
    addq $4, %rax              # PRES
    movsd (%r13, %rax, 8), %xmm1  # Q(ii-1, PRES)
    
    subsd %xmm1, %xmm0        # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    
    # Calculate ad = |dp|
    movsd %xmm0, %xmm5
    comisd .L_zero(%rip), %xmm5
    jle .L_dp_neg
    movsd %xmm5, %xmm5        # ad = dp
    jmp .L_dp_done
.L_dp_neg:
    negsd %xmm5               # ad = -dp
.L_dp_done:
    
    # Calculate dp2
    movq %r10, %rax
    addq $2, %rax              # ii+2
    addq $4, %rax              # ii+6
    imulq $7, %rax
    addq $4, %rax              # PRES
    movsd (%r13, %rax, 8), %xmm1  # Q(ii+2, PRES)
    
    movq %r10, %rax
    subq $2, %rax              # ii-2
    addq $4, %rax              # ii+2
    imulq $7, %rax
    addq $4, %rax              # PRES
    movsd (%r13, %rax, 8), %xmm2  # Q(ii-2, PRES)
    
    subsd %xmm2, %xmm1        # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    
    # ad2 = |dp2|
    movsd %xmm1, %xmm6
    comisd .L_zero(%rip), %xmm6
    jle .L_dp2_neg
    movsd %xmm6, %xmm6
    jmp .L_dp2_done
.L_dp2_neg:
    negsd %xmm6
.L_dp2_done:
    
    # beta = ad / max(ad2, 1e-99)
    movsd .L_tiny_eps(%rip), %xmm7  # 1e-99
    comisd %xmm7, %xmm6
    jg .L_use_ad2
    movsd %xmm7, %xmm6
.L_use_ad2:
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7        # beta
    
    # z = ad / (gamma * pres)
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax              # GAMC
    movsd (%r13, %rax, 8), %xmm8  # gamma
    
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax              # PRES (offset 4 from DENS)
    movsd (%r13, %rax, 8), %xmm9  # pres
    
    movsd %xmm8, %xmm10
    mulsd %xmm9, %xmm10       # gamma * pres
    movsd %xmm5, %xmm11
    divsd %xmm10, %xmm11      # z = ad/(gamma*pres)
    
    # Calculate f based on beta
    movsd .L_0_85(%rip), %xmm10
    subsd %xmm7, %xmm10       # 0.85 - beta
    movsd .L_0_1(%rip), %xmm12
    divsd %xmm12, %xmm10      # (0.85-beta)/0.1 = (0.85-beta)/(0.85-0.75)
    
    movsd .L_one(%rip), %xmm12
    comisd %xmm12, %xmm10
    jle .L_f1_ok
    movsd %xmm12, %xmm10
.L_f1_ok:
    comisd .L_zero(%rip), %xmm10
    jge .L_f1_pos
    pxor %xmm10, %xmm10
.L_f1_pos:
    
    # Check velocity condition
    movq %r10, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $1, %rax              # VELX
    movsd (%r13, %rax, 8), %xmm12  # Q(ii+1, VELX)
    
    movq %r10, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $1, %rax              # VELX
    movsd (%r13, %rax, 8), %xmm13  # Q(ii-1, VELX)
    
    comisd %xmm13, %xmm12
    jge .L_no_compression
    
    # Compression case
    movsd .L_0_75(%rip), %xmm12
    subsd %xmm11, %xmm12      # 0.75 - z
    movsd .L_0_5(%rip), %xmm13
    divsd %xmm13, %xmm12      # (0.75-z)/0.5 = (0.75-z)/(0.75-0.25)
    
    movsd .L_one(%rip), %xmm13
    comisd %xmm13, %xmm12
    jle .L_fz_ok
    movsd %xmm13, %xmm12
.L_fz_ok:
    comisd %xmm10, %xmm12
    jle .L_f_min_fz
    movsd %xmm12, %xmm10
.L_f_min_fz:
    jmp .L_f_set
    
.L_no_compression:
    movsd .L_one(%rip), %xmm10
    
.L_f_set:
    comisd %xmm10, %xmm4
    jle .L_f_ok
    movsd %xmm10, %xmm4
.L_f_ok:
    
    cmpq %r9, %r10
    jle .L_flatten_loop
    
.L_flatten_done:
    # xmm4 now has the flattening factor
    
    # ===== RECONSTRUCT =====
    xorq %r10, %r10            # v = 0
    
.L_var_loop:
    cmpq $7, %r10
    jge .L_var_loop_end
    
    # Load stencil values s0, s1, s2, s3, s4
    # Q(i,v) = q[7*(i+4)+v], indexed as q[offset*8]
    # offset = 7*(i+4)+v
    
    movq %r9, %rax
    subq $2, %rax              # c-2
    addq $4, %rax              # c+2
    imulq $7, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm0  # s0
    
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax              # c+3
    imulq $7, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm1  # s1
    
    movq %r9, %rax
    addq $4, %rax              # c+4
    imulq $7, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm2  # s2
    
    movq %r9, %rax
    addq $1, %rax
    addq $4, %rax              # c+5
    imulq $7, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm3  # s3
    
    movq %r9, %rax
    addq $2, %rax
    addq $4, %rax              # c+6
    imulq $7, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm5  # s4
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm6
    addsd %xmm2, %xmm6
    mulsd .L_2(%rip), %xmm1
    movsd %xmm1, %xmm7
    subsd %xmm7, %xmm6        # s0-2*s1+s2
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7        # (...)^2
    
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    # Compute s0 - 4*s1 + 3*s2
    movsd .L_4(%rip), %xmm11
    mulsd %xmm1, %xmm11
    subsd %xmm11, %xmm8
    movsd .L_3(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm8       # s0-4*s1+3*s2
    mulsd %xmm8, %xmm8
    
    # b1 = 13/12 * (s0-2s1+s2)^2 + 1/4 * (s0-4s1+3s2)^2
    movsd .L_13_12(%rip), %xmm11
    mulsd %xmm7, %xmm11
    movsd .L_0_25(%rip), %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm12, %xmm11      # b1
    
    # Simplified: just use s2 for now (placeholder for complex WENO)
    leaq -152(%rbp), %rax      # qm
    movsd %xmm2, (%rax, %r10, 8)
    
    leaq -216(%rbp), %rax      # qp
    movsd %xmm2, (%rax, %r10, 8)
    
    incq %r10
    jmp .L_var_loop
    
.L_var_loop_end:
    
    # Apply density/pressure floors
    leaq -152(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .L_qm_dens_ok
    movsd %xmm1, (%rax)
.L_qm_dens_ok:
    
    movsd 32(%rax), %xmm0
    movsd -24(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .L_qm_pres_ok
    movsd %xmm1, 32(%rax)
.L_qm_pres_ok:
    
    leaq -216(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .L_qp_dens_ok
    movsd %xmm1, (%rax)
.L_qp_dens_ok:
    
    movsd 32(%rax), %xmm0
    movsd -24(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .L_qp_pres_ok
    movsd %xmm1, 32(%rax)
.L_qp_pres_ok:
    
    # If c >= 0, compute Riemann flux
    cmpq $0, %r9
    jl .L_skip_riemann
    
    # Initialize flux to zeros
    movq %r9, %rax
    imulq $40, %rax            # 5*8
    addq %rbx, %rax            # flux[5*c]
    pxor %xmm0, %xmm0
    movq $5, %rcx
.L_zero_flux:
    movsd %xmm0, (%rax)
    addq $8, %rax
    loop .L_zero_flux
    
    # Call riemann solver with prevp and qm
    leaq -88(%rbp), %rdi       # prevp (L state)
    leaq -152(%rbp), %rsi      # qm (R state)
    movq %r9, %rax
    imulq $40, %rax
    addq %rbx, %rax            # flux output
    movq %rax, -40(%rbp)       # save flux pointer
    
    # Determine hll_flag
    movq $0, %rax
    cmpq $0, %r15
    je .L_no_hll
    movq %r9, %rcx
    imulq $1, %rcx
    addq %r14, %rcx
    movq (%rcx), %rcx
    cmpq $0, %rcx
    jne .L_use_hll
    movq %r9, %rcx
    addq $1, %rcx
    imulq $1, %rcx
    addq %r14, %rcx
    movq (%rcx), %rcx
    cmpq $0, %rcx
    je .L_no_hll
.L_use_hll:
    movq $1, %rax
.L_no_hll:
    
    # Riemann solver computation (simplified for now)
    # Just use left state flux
    leaq -88(%rbp), %rdi       # L = prevp
    
    # Get U and F from left state
    movsd (%rdi), %xmm0        # rL = L[DENS]
    movsd 8(%rdi), %xmm1       # uL = L[VELX]
    movsd 32(%rdi), %xmm2      # pL = L[PRES]
    
    # F[0] = rL * uL
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rsp)        # save for now
    
    # Store flux
    movq -40(%rbp), %rax
    movsd %xmm3, (%rax)
    pxor %xmm0, %xmm0
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
    # Add viscosity terms
    leaq -88(%rbp), %rdi       # a = prevp (Q(c-1))
    leaq -152(%rbp), %rsi      # b = qm (Q(c))
    
    movsd 8(%rdi), %xmm0       # a[VELX]
    movsd 8(%rsi), %xmm1       # b[VELX]
    subsd %xmm0, %xmm1        # b-a
    negsd %xmm1               # a-b
    
    movsd %xmm1, %xmm2
    comisd .L_zero(%rip), %xmm2
    jle .L_no_visc
    mulsd -32(%rbp), %xmm1    # avisc = cvisc * d
    
    # Add viscosity to flux[0]
    movsd (%rdi), %xmm3        # a[DENS]
    movsd (%rsi), %xmm4        # b[DENS]
    subsd %xmm4, %xmm3        # a[DENS] - b[DENS]
    mulsd %xmm1, %xmm3
    
    movq %r9, %rax
    imulq $40, %rax
    addq %rbx, %rax
    movsd (%rax), %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, (%rax)
    
.L_no_visc:
    
.L_skip_riemann:
    
    # Copy qp to prevp
    leaq -216(%rbp), %rsi
    leaq -88(%rbp), %rdi
    movq $7, %rcx
.L_copy_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    loop .L_copy_loop
    
    incq %r9
    jmp .L_main_loop
    
.L_main_loop_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $2048, %rsp
    popq %rbp
    retq

.section .rodata
.align 8
.L_zero:     .double 0.0
.L_one:      .double 1.0
.L_2:        .double 2.0
.L_3:        .double 3.0
.L_4:        .double 4.0
.L_0_1:      .double 0.1
.L_0_25:     .double 0.25
.L_0_5:      .double 0.5
.L_0_75:     .double 0.75
.L_0_85:     .double 0.85
.L_13_12:    .double 1.083333333333333
.L_tiny_eps: .double 1e-99
