.section .rodata
.align 8
.LC0: .double 0.0
.LC1: .double 1.0
.LC2: .double 2.0
.LC3: .double 6.0
.LC4: .double 0.25
.LC5: .double 0.1
.LC6: .double 0.6
.LC7: .double 0.3
.LC8: .double 5.0
.LC9: .double 11.0
.LC10: .double -7.0
.LC11: .double -1.0
.LC12: .double 13.0
.LC13: .double 12.0
.LC14: .double 1e-36
.LC15: .double 1e-99
.LC16: .double 0.85
.LC17: .double 0.10
.LC18: .double 0.75
.LC19: .double 0.50
.LC20: .double 0.5

.text
.globl ni_faceflux
.align 16

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp
    
    mov %rdi, %r12           // n
    mov %rsi, %r13           // q
    mov %rdx, %r14           // shock
    mov %rcx, %r15           // hybrid
    mov %r8, %rbx            // flux (from r8 register argument)
    
    movsd %xmm0, 0(%rsp)     // tiny
    movsd %xmm1, 8(%rsp)     // smalldens  
    movsd %xmm2, 16(%rsp)    // smallpres
    movsd %xmm3, 24(%rsp)    // cvisc
    
    mov $-1, %r8             // c
    
.L_main_loop:
    cmp %r12, %r8
    jg .L_main_loop_end
    
    // Compute flattening factor
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd 40(%rax), %xmm0    // Q(c, PRES)
    mov %r8, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 40(%rcx), %xmm1    // Q(c+1, PRES)
    
    mov %r8, %rdx
    sub $1, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx
    movsd 40(%rdx), %xmm2    // Q(c-1, PRES)
    
    subsd %xmm2, %xmm1
    movsd %xmm1, %xmm4       // dp = Q(c+1,PRES) - Q(c-1,PRES)
    
    mov %r8, %rcx
    add $2, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 40(%rcx), %xmm1    // Q(c+2, PRES)
    
    mov %r8, %rdx
    sub $2, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx
    movsd 40(%rdx), %xmm2    // Q(c-2, PRES)
    
    subsd %xmm2, %xmm1
    movsd %xmm1, %xmm5       // dp2 = Q(c+2,PRES) - Q(c-2,PRES)
    
    // |dp|
    xorpd %xmm6, %xmm6
    movsd %xmm4, %xmm7
    cmpeqsd %xmm7, %xmm7
    subsd %xmm4, %xmm6
    comisd .LC0(%rip), %xmm4
    jge .L_dp_pos
    movsd %xmm6, %xmm4
.L_dp_pos:
    
    // |dp2|
    xorpd %xmm6, %xmm6
    movsd %xmm5, %xmm7
    subsd %xmm5, %xmm6
    comisd .LC0(%rip), %xmm5
    jge .L_dp2_pos
    movsd %xmm6, %xmm5
.L_dp2_pos:
    
    // b = |dp| / max(|dp2|, 1e-99)
    movsd .LC15(%rip), %xmm9
    comisd %xmm9, %xmm5
    ja .L_use_dp2_val
    movsd %xmm9, %xmm5
.L_use_dp2_val:
    movsd %xmm4, %xmm6
    divsd %xmm5, %xmm6       // xmm6 = b
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm7    // Q(c, GAMC)
    movsd 40(%rax), %xmm1    // Q(c, PRES)
    
    // z = |dp| / (Q(c, GAMC) * Q(c, PRES))
    movsd %xmm7, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm4, %xmm3
    divsd %xmm5, %xmm3       // xmm3 = z
    
    // a = (0.85 - b) / 0.10
    movsd .LC16(%rip), %xmm5
    subsd %xmm6, %xmm5
    divsd .LC17(%rip), %xmm5
    
    // Clamp a to [0, 1]
    xorpd %xmm9, %xmm9
    movsd .LC1(%rip), %xmm8
    comisd %xmm8, %xmm5
    jle .L_a_not_gt_1
    movsd %xmm8, %xmm5
.L_a_not_gt_1:
    comisd %xmm9, %xmm5
    jge .L_a_not_lt_0
    movsd %xmm9, %xmm5
.L_a_not_lt_0:
    
    // f = 1.0
    movsd .LC1(%rip), %xmm10
    
    // Check if Q(c+1, VELX) < Q(c, VELX)
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm0     // Q(c+1, VELX)
    
    mov %r8, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 8(%rcx), %xmm1     // Q(c, VELX)
    
    comisd %xmm1, %xmm0
    jge .L_no_flatten
    
    // fz = (0.75 - z) / 0.50
    movsd .LC18(%rip), %xmm7
    subsd %xmm3, %xmm7
    divsd .LC19(%rip), %xmm7
    
    // Clamp fz to [0, 1]
    comisd %xmm8, %xmm7
    jle .L_fz_not_gt_1
    movsd %xmm8, %xmm7
.L_fz_not_gt_1:
    comisd %xmm9, %xmm7
    jge .L_fz_not_lt_0
    movsd %xmm9, %xmm7
.L_fz_not_lt_0:
    
    // f = max(a, fz)
    comisd %xmm7, %xmm5
    jge .L_f_is_a
    movsd %xmm7, %xmm10
    jmp .L_flatten_done
.L_f_is_a:
    movsd %xmm5, %xmm10
    
.L_flatten_done:
    // Clamp f to [0, 1]
    comisd %xmm8, %xmm10
    jle .L_f_not_gt_1
    movsd %xmm8, %xmm10
.L_f_not_gt_1:
    comisd %xmm9, %xmm10
    jge .L_f_not_lt_0
    movsd %xmm9, %xmm10
.L_f_not_lt_0:
    movsd %xmm10, 32(%rsp)   // Store f at offset 32
    jmp .L_reconstruct_start
    
.L_no_flatten:
    movsd .LC1(%rip), %xmm10
    movsd %xmm10, 32(%rsp)
    
.L_reconstruct_start:
    mov $0, %r9
.L_reconstruct_loop:
    cmp $7, %r9
    jge .L_reconstruct_done
    
    // Load 5 stencil values
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax,%r9,8), %xmm0
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax,%r9,8), %xmm1
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax,%r9,8), %xmm2
    
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax,%r9,8), %xmm3
    
    mov %r8, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax,%r9,8), %xmm4
    
    // Store stencil values on stack
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)
    movsd %xmm3, 64(%rsp)
    movsd %xmm4, 72(%rsp)
    
    // Compute cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC10(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC9(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 80(%rsp)    // cp1
    
    // Compute cp2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm1, %xmm5
    mulsd .LC11(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 88(%rsp)    // cp2
    
    // Compute cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 96(%rsp)    // cp3
    
    // Compute cm1 = (-s0 + 5*s1 + 2*s2) / 6
    movsd %xmm0, %xmm5
    mulsd .LC11(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 104(%rsp)   // cm1
    
    // Compute cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 112(%rsp)   // cm2
    
    // Compute cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm2, %xmm5
    mulsd .LC9(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC10(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 120(%rsp)   // cm3
    
    // Compute smoothness indicators b1, b2, b3
    // b1
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC12(%rip), %xmm6
    divsd .LC13(%rip), %xmm6
    
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm1, %xmm7
    subsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 128(%rsp)   // b1
    
    // b2
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC12(%rip), %xmm6
    divsd .LC13(%rip), %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 136(%rsp)   // b2
    
    // b3
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC12(%rip), %xmm6
    divsd .LC13(%rip), %xmm6
    
    movsd %xmm2, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd .LC2(%rip), %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 144(%rsp)   // b3
    
    // Compute tau = |b1 - b3|
    movsd 128(%rsp), %xmm5
    movsd 144(%rsp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm5
    jge .L_tau_pos
    subsd %xmm5, %xmm5
.L_tau_pos:
    movsd %xmm5, 152(%rsp)   // tau
    
    // b1 = 1 + tau / (b1 + 1e-36)
    movsd .LC1(%rip), %xmm5
    movsd 128(%rsp), %xmm7
    addsd .LC14(%rip), %xmm7
    movsd 152(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 128(%rsp)
    
    // b2 = 1 + tau / (b2 + 1e-36)
    movsd .LC1(%rip), %xmm5
    movsd 136(%rsp), %xmm7
    addsd .LC14(%rip), %xmm7
    movsd 152(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 136(%rsp)
    
    // b3 = 1 + tau / (b3 + 1e-36)
    movsd .LC1(%rip), %xmm5
    movsd 144(%rsp), %xmm7
    addsd .LC14(%rip), %xmm7
    movsd 152(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 144(%rsp)
    
    // Compute weights for up
    movsd 128(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    movsd 136(%rsp), %xmm6
    mulsd .LC6(%rip), %xmm6
    movsd 144(%rsp), %xmm7
    mulsd .LC7(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 160(%rsp)   // sum_p
    
    // Compute weights for um
    movsd 128(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    movsd 136(%rsp), %xmm6
    mulsd .LC6(%rip), %xmm6
    movsd 144(%rsp), %xmm7
    mulsd .LC5(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 168(%rsp)   // sum_m
    
    // Compute up
    movsd 128(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    divsd 160(%rsp), %xmm5
    movsd 80(%rsp), %xmm9
    mulsd %xmm5, %xmm9
    
    movsd 136(%rsp), %xmm5
    mulsd .LC6(%rip), %xmm5
    divsd 160(%rsp), %xmm5
    movsd 88(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    
    movsd 144(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    divsd 160(%rsp), %xmm5
    movsd 96(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    movsd %xmm9, 176(%rsp)   // up
    
    // Compute um
    movsd 128(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    divsd 168(%rsp), %xmm5
    movsd 104(%rsp), %xmm9
    mulsd %xmm5, %xmm9
    
    movsd 136(%rsp), %xmm5
    mulsd .LC6(%rip), %xmm5
    divsd 168(%rsp), %xmm5
    movsd 112(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    
    movsd 144(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    divsd 168(%rsp), %xmm5
    movsd 120(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    movsd %xmm9, 184(%rsp)   // um
    
    // Apply flattening: um = f*um + (1-f)*s2
    movsd 184(%rsp), %xmm5
    movsd 32(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .LC1(%rip), %xmm7
    subsd 32(%rsp), %xmm7
    movsd 56(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 184(%rsp)
    
    // Apply flattening: up = f*up + (1-f)*s2
    movsd 176(%rsp), %xmm5
    movsd 32(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .LC1(%rip), %xmm7
    subsd 32(%rsp), %xmm7
    movsd 56(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 176(%rsp)
    
    // Check monotonicity: (up - s2) * (s2 - um) <= 0
    movsd 176(%rsp), %xmm5
    subsd 56(%rsp), %xmm5
    movsd 56(%rsp), %xmm6
    movsd 184(%rsp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm5
    comisd .LC0(%rip), %xmm5
    jg .L_not_monotone
    
    // Store um and up
    movsd 184(%rsp), %xmm5
    movsd %xmm5, 192(%rsp,%r9,8)
    movsd 176(%rsp), %xmm5
    movsd %xmm5, 256(%rsp,%r9,8)
    jmp .L_reconstruct_next
    
.L_not_monotone:
    movsd 56(%rsp), %xmm5
    movsd %xmm5, 192(%rsp,%r9,8)
    movsd %xmm5, 256(%rsp,%r9,8)
    
.L_reconstruct_next:
    inc %r9
    jmp .L_reconstruct_loop
    
.L_reconstruct_done:
    // Apply density/pressure floors to qm
    movsd 8(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qm_dens_ok
    movsd %xmm0, 192(%rsp)
.L_qm_dens_ok:
    
    movsd 16(%rsp), %xmm0
    movsd 216(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qm_pres_ok
    movsd %xmm0, 216(%rsp)
.L_qm_pres_ok:
    
    // Apply density/pressure floors to qp
    movsd 8(%rsp), %xmm0
    movsd 256(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qp_dens_ok
    movsd %xmm0, 256(%rsp)
.L_qp_dens_ok:
    
    movsd 16(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qp_pres_ok
    movsd %xmm0, 280(%rsp)
.L_qp_pres_ok:
    
    cmp $0, %r8
    jl .L_skip_riemann
    
    // Copy prevp to conserved variables if this is the first iteration
    // We'll compute conserved for prevp and qm and then the Riemann solver
    
    // First, compute conserved and physical fluxes for left state
    movsd 144(%rsp), %xmm0   // prevp[DENS]
    movsd 152(%rsp), %xmm1   // prevp[VELX]
    movsd 160(%rsp), %xmm2   // prevp[VELY]
    movsd 168(%rsp), %xmm3   // prevp[VELZ]
    movsd 176(%rsp), %xmm4   // prevp[PRES]
    movsd 184(%rsp), %xmm5   // prevp[RHOE]
    
    // u_L[0] = rho
    movsd %xmm0, 320(%rsp)
    
    // u_L[1] = rho * velx
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 328(%rsp)
    
    // u_L[2] = rho * vely
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 336(%rsp)
    
    // u_L[3] = rho * velz
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 344(%rsp)
    
    // u_L[4] = 0.5*rho*(vx^2+vy^2+vz^2) + rhoe
    movsd .LC20(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 352(%rsp)
    
    // f_L[v] = u_L[v] * velx
    mov $0, %r10
.L_flux_L_loop:
    cmp $5, %r10
    jge .L_flux_L_done
    movsd 320(%rsp,%r10,8), %xmm0
    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 360(%rsp,%r10,8)
    inc %r10
    jmp .L_flux_L_loop
.L_flux_L_done:
    
    // f_L[1] += pres
    movsd 328(%rsp), %xmm0
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm0
    movsd %xmm0, 368(%rsp)
    
    // f_L[4] = (u_L[4] + pres) * velx
    movsd 352(%rsp), %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, 400(%rsp)
    
    // Now compute for right state (qm)
    movsd 192(%rsp), %xmm0   // qm[DENS]
    movsd 200(%rsp), %xmm1   // qm[VELX]
    movsd 208(%rsp), %xmm2   // qm[VELY]
    movsd 216(%rsp), %xmm3   // qm[VELZ]
    movsd 224(%rsp), %xmm4   // qm[PRES]
    movsd 232(%rsp), %xmm5   // qm[RHOE]
    
    // u_R[0] = rho
    movsd %xmm0, 408(%rsp)
    
    // u_R[1] = rho * velx
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 416(%rsp)
    
    // u_R[2] = rho * vely
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 424(%rsp)
    
    // u_R[3] = rho * velz
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 432(%rsp)
    
    // u_R[4] = 0.5*rho*(vx^2+vy^2+vz^2) + rhoe
    movsd .LC20(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 440(%rsp)
    
    // f_R[v] = u_R[v] * velx
    mov $0, %r10
.L_flux_R_loop:
    cmp $5, %r10
    jge .L_flux_R_done
    movsd 408(%rsp,%r10,8), %xmm0
    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 448(%rsp,%r10,8)
    inc %r10
    jmp .L_flux_R_loop
.L_flux_R_done:
    
    // f_R[1] += pres
    movsd 416(%rsp), %xmm0
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm0
    movsd %xmm0, 456(%rsp)
    
    // f_R[4] = (u_R[4] + pres) * velx
    movsd 440(%rsp), %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, 488(%rsp)
    
    // Check if should use HLL
    mov $0, %r10
    cmp $0, %r15
    je .L_use_hll_default
    
    // Check shock indicators
    mov %r8, %rax
    add $1, %rax
    cmp $0, (%r14,%rax,8)
    jne .L_use_hll_set
    mov %r8, %rax
    cmp $0, (%r14,%rax,8)
    je .L_use_hll_default
    
.L_use_hll_set:
    mov $1, %r10
    
.L_use_hll_default:
    // Compute wave speeds
    movsd 192(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 200(%rsp), %xmm3
    subsd %xmm2, %xmm3
    
    movsd 144(%rsp), %xmm4
    movsd 176(%rsp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 152(%rsp), %xmm7
    subsd %xmm6, %xmm7
    
    comisd %xmm7, %xmm3
    jge .L_sl_is_left
    movsd %xmm7, %xmm3
.L_sl_is_left:
    movsd %xmm3, 496(%rsp)   // sl
    
    movsd 192(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 200(%rsp), %xmm3
    addsd %xmm2, %xmm3
    
    movsd 144(%rsp), %xmm4
    movsd 176(%rsp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 152(%rsp), %xmm7
    addsd %xmm6, %xmm7
    
    comisd %xmm3, %xmm7
    jle .L_sr_is_right
    movsd %xmm7, %xmm3
.L_sr_is_right:
    movsd %xmm3, 504(%rsp)   // sr
    
    // Check for zero mass
    movsd 496(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jle .L_check_sr_zero
    
    // Check m < tiny
    movsd 0(%rsp), %xmm2
    movsd 192(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .L_check_m_left
    movsd %xmm1, %xmm0
.L_check_m_left:
    movsd 224(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .L_check_m_pres_l
    movsd %xmm1, %xmm0
.L_check_m_pres_l:
    movsd 176(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .L_check_m_pres_r
    movsd %xmm1, %xmm0
.L_check_m_pres_r:
    comisd %xmm2, %xmm0
    jge .L_not_tiny
    
    // Tiny mass, set flux to zero
    mov $0, %r10
.L_set_zero_flux_loop:
    cmp $5, %r10
    jge .L_skip_riemann
    movsd .LC0(%rip), %xmm0
    mov %r8, %rax
    imul $5, %rax
    add $0, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r10
    jmp .L_set_zero_flux_loop
    
.L_check_sr_zero:
    movsd 504(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jge .L_not_tiny
    
    // sr < 0, set flux to right flux
    mov $0, %r10
.L_set_right_flux_loop:
    cmp $5, %r10
    jge .L_skip_riemann
    movsd 448(%rsp,%r10,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r10
    jmp .L_set_right_flux_loop
    
.L_not_tiny:
    // Use HLL or full Riemann
    movsd 496(%rsp), %xmm0
    movsd 504(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 512(%rsp)   // sr - sl
    
    cmp $0, %r10
    jne .L_apply_hll_only
    
    // Check if sl > 0
    comisd .LC0(%rip), %xmm0
    jg .L_use_left_flux
    
    // Check if sr < 0
    movsd 504(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jl .L_use_right_flux
    
    // HLL average
    mov $0, %r10
.L_hll_avg_loop:
    cmp $5, %r10
    jge .L_skip_riemann
    
    movsd 504(%rsp), %xmm0
    movsd 360(%rsp,%r10,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd 496(%rsp), %xmm2
    movsd 448(%rsp,%r10,8), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 512(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    movsd 504(%rsp), %xmm2
    movsd 496(%rsp), %xmm1
    movsd 416(%rsp,%r10,8), %xmm3
    movsd 328(%rsp,%r10,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    
    movsd 512(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    
    inc %r10
    jmp .L_hll_avg_loop
    
.L_apply_hll_only:
    // Use only HLL solver (same as above)
    mov $0, %r10
.L_hll_only_loop:
    cmp $5, %r10
    jge .L_skip_riemann
    
    movsd 504(%rsp), %xmm0
    movsd 360(%rsp,%r10,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd 496(%rsp), %xmm2
    movsd 448(%rsp,%r10,8), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 512(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    movsd 504(%rsp), %xmm2
    movsd 496(%rsp), %xmm1
    movsd 416(%rsp,%r10,8), %xmm3
    movsd 328(%rsp,%r10,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    
    movsd 512(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    
    inc %r10
    jmp .L_hll_only_loop
    
.L_use_left_flux:
    mov $0, %r10
.L_use_left_loop:
    cmp $5, %r10
    jge .L_skip_riemann
    movsd 360(%rsp,%r10,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r10
    jmp .L_use_left_loop
    
.L_use_right_flux:
    mov $0, %r10
.L_use_right_loop:
    cmp $5, %r10
    jge .L_skip_riemann
    movsd 448(%rsp,%r10,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r10
    jmp .L_use_right_loop
    
.L_skip_riemann:
    // Handle viscosity
    movsd 24(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    je .L_skip_visc
    
    cmp $0, %r8
    jl .L_skip_visc
    
    // Compute viscosity coefficient
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm1     // Q(c-1, VELX)
    movsd 200(%rsp), %xmm2
    subsd %xmm2, %xmm1
    
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm1
    jle .L_visc_d_zero
    mulsd 24(%rsp), %xmm1
    jmp .L_visc_d_ready
    
.L_visc_d_zero:
    xorpd %xmm1, %xmm1
    
.L_visc_d_ready:
    movsd %xmm1, 520(%rsp)   // nu
    
    // Compute conserved for cell c-1
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd 0(%rax), %xmm0     // rho
    movsd 8(%rax), %xmm1     // velx
    movsd 16(%rax), %xmm2    // vely
    movsd 24(%rax), %xmm3    // velz
    movsd 32(%rax), %xmm4    // pres
    movsd 40(%rax), %xmm5    // rhoe
    
    // Store for later use
    movsd %xmm0, 528(%rsp)
    movsd %xmm1, 536(%rsp)
    movsd %xmm2, 544(%rsp)
    movsd %xmm3, 552(%rsp)
    movsd %xmm5, 560(%rsp)
    
    // u[0] = rho
    movsd %xmm0, 568(%rsp)
    
    // u[1] = rho*velx
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 576(%rsp)
    
    // u[2] = rho*vely
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 584(%rsp)
    
    // u[3] = rho*velz
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 592(%rsp)
    
    // u[4] = 0.5*rho*(vx^2+vy^2+vz^2) + rhoe
    movsd .LC20(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 600(%rsp)
    
    // Add viscous correction
    mov $0, %r10
.L_add_visc_loop:
    cmp $5, %r10
    jge .L_skip_visc
    
    movsd 520(%rsp), %xmm0   // nu
    movsd 568(%rsp,%r10,8), %xmm1   // u_left
    movsd 408(%rsp,%r10,8), %xmm2   // u_right (qm)
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    add %rax, %r10
    movsd (%rbx,%r10,8), %xmm1
    subsd $40, %r10
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r10,8)
    add $8, %rbx
    
    inc %r10
    jmp .L_add_visc_loop
    
.L_skip_visc:
    // Copy qp to prevp for next iteration
    mov $0, %r9
.L_copy_qp_loop:
    cmp $7, %r9
    jge .L_copy_qp_done
    movsd 256(%rsp,%r9,8), %xmm0
    movsd %xmm0, 144(%rsp,%r9,8)
    inc %r9
    jmp .L_copy_qp_loop
    
.L_copy_qp_done:
    inc %r8
    jmp .L_main_loop
    
.L_main_loop_end:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
