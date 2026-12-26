.section .rodata
.align 8
const_13_12: .double 1.08333333333333333
const_0_25: .double 0.25
const_1_6: .double 0.16666666666666667
const_1e_neg_36: .double 1.0e-36
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1: .double 1.0
const_2: .double 2.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0

.globl spark_weno
.text
spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $240, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, r8=qm, r9=qp
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = q
    movq %rdx, %r14          # r14 = flat
    movq %r8, %r15           # r15 = qm
    movq %r9, %rbx           # rbx = qp
    movsd %xmm0, -16(%rbp)   # [rbp-16] = smalldens
    movsd %xmm1, -24(%rbp)   # [rbp-24] = smallpres
    
    xorq %r9, %r9            # r9 = i (cell index)
    
.L_cell_loop:
    cmpq %r12, %r9
    jge .L_done
    
    # Load flat[i]
    movsd (%r14, %r9, 8), %xmm14
    
    xorq %r10, %r10          # r10 = v (variable index)
    
.L_var_loop:
    cmpq $7, %r10
    jge .L_var_done
    
    # Load stencil: s0, s1, s2, s3, s4
    # Index into q: cell i, variable v -> q[7*(i+2) + v]
    # For s_j from cell (i-2+j): q[7*(i-2+j+2) + v] = q[7*(i+j) + v]
    movq %r9, %rax
    imulq $7, %rax
    addq %r10, %rax          # rax = 7*i + v (element index)
    movsd (%r13, %rax, 8), %xmm0     # s0 = q[7*i + v]
    movsd 56(%r13, %rax, 8), %xmm1   # s1 = q[7*(i+1) + v]
    movsd 112(%r13, %rax, 8), %xmm2  # s2 = q[7*(i+2) + v]
    movsd 168(%r13, %rax, 8), %xmm3  # s3 = q[7*(i+3) + v]
    movsd 224(%r13, %rax, 8), %xmm4  # s4 = q[7*(i+4) + v]
    
    # Compute smoothness measures b1, b2, b3
    # b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5       # s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6       # square
    mulsd const_13_12(%rip), %xmm6
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm7, %xmm5       # s0 - 4*s1 + 3*s2
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7       # square
    mulsd const_0_25(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 0(%rsp)     # b1 at [rsp]
    
    # b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    movsd %xmm1, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm6, %xmm5       # s1 - 2*s2 + s3
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd const_13_12(%rip), %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5       # s1 - s3
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd const_0_25(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 8(%rsp)     # b2 at [rsp+8]
    
    # b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm6, %xmm5       # s2 - 2*s3 + s4
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd const_13_12(%rip), %xmm6
    
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5       # 3*s2 - 4*s3 + s4
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd const_0_25(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 16(%rsp)    # b3 at [rsp+16]
    
    # tau = |b1 - b3|
    movsd 0(%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    subsd %xmm6, %xmm5       # b1 - b3
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jae .L_tau_pos
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, 24(%rsp)
    jmp .L_tau_done
.L_tau_pos:
    movsd %xmm5, 24(%rsp)
.L_tau_done:
    
    # Compute c1, c2, c3
    movsd 24(%rsp), %xmm7    # tau
    
    movsd 0(%rsp), %xmm5     # b1
    addsd const_1e_neg_36(%rip), %xmm5
    movsd %xmm7, %xmm6
    divsd %xmm5, %xmm6       # tau / (b1 + eps)
    addsd const_1(%rip), %xmm6
    movsd %xmm6, 32(%rsp)    # c1
    
    movsd 8(%rsp), %xmm5     # b2
    addsd const_1e_neg_36(%rip), %xmm5
    movsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    addsd const_1(%rip), %xmm6
    movsd %xmm6, 40(%rsp)    # c2
    
    movsd 16(%rsp), %xmm5    # b3
    addsd const_1e_neg_36(%rip), %xmm5
    movsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    addsd const_1(%rip), %xmm6
    movsd %xmm6, 48(%rsp)    # c3
    
    # Right face candidates and weighted sum
    # cand1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm5
    mulsd const_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd const_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm5, 56(%rsp)
    
    # cand2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm2, %xmm5
    mulsd const_5(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd const_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm5, 64(%rsp)
    
    # cand3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm5
    mulsd const_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd const_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm5, 72(%rsp)
    
    # Weighted right value
    movsd 32(%rsp), %xmm5    # c1
    mulsd const_0_1(%rip), %xmm5
    movsd 40(%rsp), %xmm6    # c2
    mulsd const_0_6(%rip), %xmm6
    movsd 48(%rsp), %xmm7    # c3
    mulsd const_0_3(%rip), %xmm7
    
    movsd %xmm5, %xmm11
    addsd %xmm6, %xmm11
    addsd %xmm7, %xmm11      # sum of weights
    
    movsd 56(%rsp), %xmm5
    mulsd 32(%rsp), %xmm5
    mulsd const_0_1(%rip), %xmm5
    movsd 64(%rsp), %xmm6
    mulsd 40(%rsp), %xmm6
    mulsd const_0_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 72(%rsp), %xmm6
    mulsd 48(%rsp), %xmm6
    mulsd const_0_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm11, %xmm5
    movsd %xmm5, 80(%rsp)    # qp_unblended
    
    # Left face candidates
    # cand1 = (-s0 + 5*s1 + 2*s2) / 6
    movsd %xmm1, %xmm5
    mulsd const_5(%rip), %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm5, 56(%rsp)
    
    # cand2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm5
    mulsd const_2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd const_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm5, 64(%rsp)
    
    # cand3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm2, %xmm5
    mulsd const_11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd const_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd const_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm5, 72(%rsp)
    
    # Weighted left value
    movsd 32(%rsp), %xmm5    # c1
    mulsd const_0_3(%rip), %xmm5
    movsd 40(%rsp), %xmm6    # c2
    mulsd const_0_6(%rip), %xmm6
    movsd 48(%rsp), %xmm7    # c3
    mulsd const_0_1(%rip), %xmm7
    
    movsd %xmm5, %xmm11
    addsd %xmm6, %xmm11
    addsd %xmm7, %xmm11
    
    movsd 56(%rsp), %xmm5
    mulsd 32(%rsp), %xmm5
    mulsd const_0_3(%rip), %xmm5
    movsd 64(%rsp), %xmm6
    mulsd 40(%rsp), %xmm6
    mulsd const_0_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 72(%rsp), %xmm6
    mulsd 48(%rsp), %xmm6
    mulsd const_0_1(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd %xmm11, %xmm5
    movsd %xmm5, 88(%rsp)    # qm_unblended
    
    # Blend with flat parameter
    movsd 80(%rsp), %xmm5    # qp_unblended
    movsd 88(%rsp), %xmm6    # qm_unblended
    movsd const_1(%rip), %xmm7
    subsd %xmm14, %xmm7      # 1 - flat[i]
    
    movsd %xmm5, %xmm11
    mulsd %xmm14, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm11     # qp_blended
    
    movsd %xmm6, %xmm5
    mulsd %xmm14, %xmm5
    movsd %xmm2, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm5      # qm_blended
    
    # Monotonicity constraint
    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12      # qp - s2
    movsd %xmm2, %xmm13
    subsd %xmm5, %xmm13      # s2 - qm
    mulsd %xmm13, %xmm12     # product
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm12
    ja .L_no_flatten
    movsd %xmm2, %xmm5       # use s2 for qm
    movsd %xmm2, %xmm11      # use s2 for qp
.L_no_flatten:
    
    # Write output
    movq %r9, %rax
    imulq $7, %rax
    addq %r10, %rax
    movsd %xmm5, (%r15, %rax, 8)   # qm[7*i+v]
    movsd %xmm11, (%rbx, %rax, 8)  # qp[7*i+v]
    
    incq %r10
    jmp .L_var_loop
    
.L_var_done:
    # Apply density and pressure floors
    movq %r9, %rax
    imulq $7, %rax
    
    # density floor (variable 0)
    movsd -16(%rbp), %xmm5   # smalldens
    movsd (%r15, %rax, 8), %xmm6
    comisd %xmm6, %xmm5
    jbe .L_qm_dens_ok
    movsd %xmm5, (%r15, %rax, 8)
.L_qm_dens_ok:
    
    movsd (%rbx, %rax, 8), %xmm6
    comisd %xmm6, %xmm5
    jbe .L_qp_dens_ok
    movsd %xmm5, (%rbx, %rax, 8)
.L_qp_dens_ok:
    
    # pressure floor (variable 4)
    movsd -24(%rbp), %xmm5   # smallpres
    movq %r9, %rax
    imulq $7, %rax
    addq $4, %rax
    
    movsd (%r15, %rax, 8), %xmm6
    comisd %xmm6, %xmm5
    jbe .L_qm_pres_ok
    movsd %xmm5, (%r15, %rax, 8)
.L_qm_pres_ok:
    
    movsd (%rbx, %rax, 8), %xmm6
    comisd %xmm6, %xmm5
    jbe .L_qp_pres_ok
    movsd %xmm5, (%rbx, %rax, 8)
.L_qp_pres_ok:
    
    incq %r9
    jmp .L_cell_loop
    
.L_done:
    addq $240, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
