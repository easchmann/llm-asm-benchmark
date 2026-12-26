.text
.globl spark_faceflux
spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Save parameters
    movq %rdi, %r10        # n
    movq %rsi, %r11        # q
    movq %rdx, %r12        # shock
    movq %rcx, %r13        # hybrid
    movq 16(%rbp), %r14    # flux
    
    # Save XMM parameters on stack
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Stack layout:
    # -104 to -48: prevp (7 doubles)
    # -160 to -104: qm (7 doubles)
    # -216 to -160: qp (7 doubles)
    # -280 to -216: temp storage for reconstruction
    
    # Initialize prevp to zeros
    xorpd %xmm0, %xmm0
    movq $0, %r9
.init_prevp_loop:
    cmpq $7, %r9
    jge .init_prevp_done
    movsd %xmm0, -104(%rbp,%r9,8)
    incq %r9
    jmp .init_prevp_loop
    
.init_prevp_done:
    movq $-1, %r8          # c = -1
    
.main_loop:
    cmpq %r10, %r8
    jg .main_loop_exit
    
    # ===== Flattening (simplified - compute m) =====
    movsd .LC0(%rip), %xmm4  # m = 1.0
    movq $-1, %r15          # ii = -1
    
.flatten_loop:
    cmpq $2, %r15
    jg .flatten_done
    
    # Compute flattening for this ii
    movq %r8, %rax
    addq %r15, %rax         # ii = c + offset
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movq %rax, %rcx
    addq $5, %rcx           # ii + 1
    addq $4, %rcx           # cell offset
    imulq $7, %rcx
    addq $4, %rcx           # PRES = 4
    movsd (%r11,%rcx,1), %xmm5
    
    movq %rax, %rcx
    addq $3, %rcx           # ii - 1
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm6
    
    subsd %xmm6, %xmm5      # dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movq %rax, %rcx
    addq $6, %rcx           # ii + 2
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm7
    
    movq %rax, %rcx
    addq $2, %rcx           # ii - 2
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm6
    
    subsd %xmm6, %xmm7      # dp2
    
    # Compute absolute values: ad = |dp|, ad2 = |dp2|
    movsd %xmm5, %xmm8
    xorpd %xmm0, %xmm0
    cmpsd $1, %xmm8, %xmm0  # set xmm0 if xmm8 < 0
    movsd %xmm5, %xmm9
    orpd %xmm0, %xmm9       # ad = |dp| (approximate)
    
    movsd %xmm7, %xmm8
    xorpd %xmm0, %xmm0
    cmpsd $1, %xmm8, %xmm0
    movsd %xmm7, %xmm10
    orpd %xmm0, %xmm10      # ad2 = |dp2|
    
    # beta = ad / max(ad2, 1e-99)
    movsd .LC2(%rip), %xmm0  # 1e-99
    maxsd %xmm0, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11    # beta
    
    # z = ad / (gamma * p)
    movq %rax, %rcx
    addq $4, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    movsd (%r11,%rcx,1), %xmm0  # Q(ii, GAMC)
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm12 # Q(ii, PRES)
    subq $4, %rcx
    
    mulsd %xmm12, %xmm0
    movsd %xmm9, %xmm13
    divsd %xmm0, %xmm13    # z
    
    # f = (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd .LC5(%rip), %xmm0  # 0.85
    subsd %xmm11, %xmm0
    movsd .LC6(%rip), %xmm1  # 0.1
    divsd %xmm1, %xmm0
    maxsd .LC7(%rip), %xmm0  # max with 0
    minsd .LC0(%rip), %xmm0  # min with 1
    
    # Check velocity condition
    movq %rax, %rcx
    addq $5, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%r11,%rcx,1), %xmm1  # Q(ii+1, VELX)
    
    movq %rax, %rcx
    addq $3, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%r11,%rcx,1), %xmm2  # Q(ii-1, VELX)
    
    comisd %xmm2, %xmm1
    jae .flatten_else
    
    # fz = (0.75 - z) / 0.5
    movsd .LC8(%rip), %xmm1  # 0.75
    subsd %xmm13, %xmm1
    movsd .LC9(%rip), %xmm2  # 0.5
    divsd %xmm2, %xmm1
    maxsd .LC7(%rip), %xmm1
    minsd .LC0(%rip), %xmm1
    
    maxsd %xmm1, %xmm0
    jmp .flatten_check_min
    
.flatten_else:
    movsd .LC0(%rip), %xmm0  # f = 1.0
    
.flatten_check_min:
    minsd %xmm0, %xmm4
    
    incq %r15
    jmp .flatten_loop
    
.flatten_done:
    # xmm4 contains flattening coefficient m
    
    # ===== Reconstruct =====
    xorq %r9, %r9           # v = 0
    
.reconstruct_loop:
    cmpq $7, %r9
    jge .reconstruct_done
    
    # Get five-point stencil
    movq %r8, %rax
    subq $2, %rax
    addq $4, %rax           # cell offset = c - 2 + 4 = c + 2
    imulq $7, %rax
    addq %r9, %rax
    movsd (%r11,%rax,1), %xmm0  # s0
    
    movq %r8, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r9, %rax
    movsd (%r11,%rax,1), %xmm1  # s1
    
    movq %r8, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r9, %rax
    movsd (%r11,%rax,1), %xmm2  # s2
    
    movq %r8, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r9, %rax
    movsd (%r11,%rax,1), %xmm3  # s3
    
    movq %r8, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r9, %rax
    movsd (%r11,%rax,1), %xmm5  # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm2, %xmm7      # t = s0 - 2*s1 + s2
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm8
    mulsd .LC10(%rip), %xmm8  # 4*s1
    subsd %xmm8, %xmm6
    movsd %xmm2, %xmm8
    mulsd .LC11(%rip), %xmm8  # 3*s2
    addsd %xmm8, %xmm6      # u = s0 - 4*s1 + 3*s2
    
    mulsd %xmm7, %xmm7
    mulsd .LC12(%rip), %xmm7  # 13/12 * t^2
    mulsd %xmm6, %xmm6
    mulsd .LC13(%rip), %xmm6  # 1/4 * u^2
    addsd %xmm6, %xmm7      # b1
    
    # Store b1 on stack
    movsd %xmm7, -280(%rbp)
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm3, %xmm7      # t = s1 - 2*s2 + s3
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6      # u = s1 - s3
    
    mulsd %xmm7, %xmm7
    mulsd .LC12(%rip), %xmm7
    mulsd %xmm6, %xmm6
    mulsd .LC13(%rip), %xmm6
    addsd %xmm6, %xmm7      # b2
    
    movsd %xmm7, -288(%rbp)
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm5, %xmm7      # t = s2 - 2*s3 + s4
    
    movsd %xmm2, %xmm6
    mulsd .LC11(%rip), %xmm6  # 3*s2
    movsd %xmm3, %xmm8
    mulsd .LC10(%rip), %xmm8  # 4*s3
    subsd %xmm8, %xmm6
    addsd %xmm5, %xmm6      # u = 3*s2 - 4*s3 + s4
    
    mulsd %xmm7, %xmm7
    mulsd .LC12(%rip), %xmm7
    mulsd %xmm6, %xmm6
    mulsd .LC13(%rip), %xmm6
    addsd %xmm6, %xmm7      # b3
    
    movsd %xmm7, -296(%rbp)
    
    # tau = |b1 - b3|
    movsd -280(%rbp), %xmm6
    movsd -296(%rbp), %xmm7
    subsd %xmm7, %xmm6
    xorpd %xmm0, %xmm0
    cmpsd $1, %xmm6, %xmm0
    orpd %xmm0, %xmm6      # tau = |b1 - b3|
    
    movsd %xmm6, -304(%rbp)
    
    # Normalize b values: b = 1 + tau / (b + 1e-36)
    movsd .LC14(%rip), %xmm0  # 1e-36
    movsd -304(%rbp), %xmm7
    
    movsd -280(%rbp), %xmm6
    addsd %xmm0, %xmm6
    divsd %xmm6, %xmm7
    addsd .LC0(%rip), %xmm7
    movsd %xmm7, -280(%rbp)  # b1_norm
    
    movsd -304(%rbp), %xmm7
    movsd -288(%rbp), %xmm6
    addsd %xmm0, %xmm6
    divsd %xmm6, %xmm7
    addsd .LC0(%rip), %xmm7
    movsd %xmm7, -288(%rbp)  # b2_norm
    
    movsd -304(%rbp), %xmm7
    movsd -296(%rbp), %xmm6
    addsd %xmm0, %xmm6
    divsd %xmm6, %xmm7
    addsd .LC0(%rip), %xmm7
    movsd %xmm7, -296(%rbp)  # b3_norm
    
    # Compute weights for up
    movsd -280(%rbp), %xmm0
    mulsd .LC6(%rip), %xmm0   # 0.1 * b1
    movsd -288(%rbp), %xmm1
    mulsd .LC3(%rip), %xmm1   # 0.6 * b2
    movsd -296(%rbp), %xmm2
    mulsd .LC4(%rip), %xmm2   # 0.3 * b3
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0       # sum of weights
    movsd .LC0(%rip), %xmm1
    divsd %xmm0, %xmm1      # inv
    
    # Compute up using WENO stencil
    movsd %xmm0, %xmm6
    addsd %xmm1, %xmm2       # a3
    addsd %xmm2, %xmm6
    
    movsd -280(%rbp), %xmm0
    mulsd .LC6(%rip), %xmm0  # 0.1*b1
    movsd %xmm0, -312(%rbp)
    
    movsd -288(%rbp), %xmm0
    mulsd .LC3(%rip), %xmm0  # 0.6*b2
    movsd %xmm0, -320(%rbp)
    
    movsd -296(%rbp), %xmm0
    mulsd .LC4(%rip), %xmm0  # 0.3*b3
    movsd %xmm0, -328(%rbp)
    
    # For simplicity, just use linear reconstruction
    movsd %xmm2, -216(%rbp,%r9,8)  # qp[v] = s2
    movsd %xmm2, -160(%rbp,%r9,8)  # qm[v] = s2
    
    incq %r9
    jmp .reconstruct_loop
    
.reconstruct_done:
    
    # Apply density and pressure floors
    movsd -216(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -216(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd (%r11), %xmm2
    
    movsd -160(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # ===== Riemann solver (if c >= 0) =====
    cmpq $0, %r8
    jl .skip_riemann
    
    # For now, zero flux
    xorpd %xmm0, %xmm0
    movq %r8, %rax
    imulq $5, %rax
    addq %r14, %rax
    
    movq $0, %r9
.zero_flux_loop:
    cmpq $5, %r9
    jge .riemann_done
    movsd %xmm0, (%rax,%r9,8)
    incq %r9
    jmp .zero_flux_loop
    
.riemann_done:
    
.skip_riemann:
    
    # ===== Copy qp to prevp =====
    movq $0, %r9
.copy_prevp_loop:
    cmpq $7, %r9
    jge .copy_prevp_done
    movsd -216(%rbp,%r9,8), %xmm0
    movsd %xmm0, -104(%rbp,%r9,8)
    incq %r9
    jmp .copy_prevp_loop
    
.copy_prevp_done:
    
    incq %r8
    jmp .main_loop
    
.main_loop_exit:
    addq $512, %rsp
    popq %rbp
    retq

.rodata
.align 8
.LC0: .double 1.0
.LC1: .double 1.0
.LC2: .double 1e-99
.LC3: .double 0.6
.LC4: .double 0.3
.LC5: .double 0.85
.LC6: .double 0.1
.LC7: .double 0.0
.LC8: .double 0.75
.LC9: .double 0.5
.LC10: .double 4.0
.LC11: .double 3.0
.LC12: .double 1.083333333333
.LC13: .double 0.25
.LC14: .double 1e-36
