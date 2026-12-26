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
    mov 48(%rbp), %rbx       // flux
    
    movsd %xmm0, 0(%rsp)     // tiny
    movsd %xmm1, 8(%rsp)     // smalldens  
    movsd %xmm2, 16(%rsp)    // smallpres
    movsd %xmm3, 24(%rsp)    // cvisc
    
    mov $-1, %r8             // c
    
.L_main_loop:
    cmp %r12, %r8
    jg .L_main_loop_end
    
    // Compute indices for cells
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    // %rax = &Q(c, 0)
    
    // Load pressure values for flattening
    movsd 40(%rax), %xmm0     // Q(c, PRES)
    
    mov %r8, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 40(%rcx), %xmm1     // Q(c+1, PRES)
    
    mov %r8, %rdx
    sub $1, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx
    movsd 40(%rdx), %xmm2     // Q(c-1, PRES)
    
    // dp = Q(c+1, PRES) - Q(c-1, PRES)
    movsd %xmm1, %xmm4
    subsd %xmm2, %xmm4
    
    mov %r8, %rcx
    add $2, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 40(%rcx), %xmm1     // Q(c+2, PRES)
    
    mov %r8, %rdx
    sub $2, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx
    movsd 40(%rdx), %xmm2     // Q(c-2, PRES)
    
    // dp2 = Q(c+2, PRES) - Q(c-2, PRES)
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    
    // Compute |dp|
    xorpd %xmm6, %xmm6
    movsd %xmm4, %xmm7
    subsd %xmm4, %xmm6        // xmm6 = -dp
    comisd .LC0(%rip), %xmm4
    jge .L_dp_pos
    movsd %xmm6, %xmm4
.L_dp_pos:
    
    // Compute |dp2|
    xorpd %xmm6, %xmm6
    movsd %xmm5, %xmm7
    subsd %xmm5, %xmm6        // xmm6 = -dp2
    comisd .LC0(%rip), %xmm5
    jge .L_dp2_pos
    movsd %xmm6, %xmm5
.L_dp2_pos:
    
    // b = |dp| / max(|dp2|, 1e-99)
    comisd .LC15(%rip), %xmm5
    ja .L_use_dp2
    movsd .LC15(%rip), %xmm5
.L_use_dp2:
    movsd %xmm4, %xmm6
    divsd %xmm5, %xmm6        // xmm6 = b
    
    // Reload Q(c, PRES) and other values
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm7     // Q(c, GAMC)
    movsd 40(%rax), %xmm1     // Q(c, PRES)
    movsd 160(%rax), %xmm2    // Q(c, RHOE)
    
    // z = |dp| / (Q(c, GAMC) * Q(c, PRES))
    movsd %xmm7, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm4, %xmm3
    divsd %xmm5, %xmm3        // xmm3 = z
    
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
    movsd 8(%rax), %xmm0      // Q(c+1, VELX)
    
    mov %r8, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 8(%rcx), %xmm1      // Q(c, VELX)
    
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
    movsd %xmm10, 128(%rsp)
    jmp .L_reconstruct_start
    
.L_no_flatten:
    movsd .LC1(%rip), %xmm10
    comisd %xmm8, %xmm10
    jle .L_flatten_done2
    movsd %xmm8, %xmm10
.L_flatten_done2:
    movsd %xmm10, 128(%rsp)
    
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
    
    // Store stencil values
    movsd %xmm0, 136(%rsp)
    movsd %xmm1, 144(%rsp)
    movsd %xmm2, 152(%rsp)
    movsd %xmm3, 160(%rsp)
    movsd %xmm4, 168(%rsp)
    
    // Compute cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC10(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC9(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 176(%rsp)
    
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
    movsd %xmm5, 184(%rsp)
    
    // Compute cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 192(%rsp)
    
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
    movsd %xmm5, 200(%rsp)
    
    // Compute cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 208(%rsp)
    
    // Compute cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm2, %xmm5
    mulsd .LC9(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC10(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC3(%rip), %xmm5
    movsd %xmm5, 216(%rsp)
    
    // Compute smoothness indicators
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
    addsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm0, %xmm7
    subsd %xmm1, %xmm7
    mulsd .LC2(%rip), %xmm7
    addsd %xmm1, %xmm7
    subsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 224(%rsp)
    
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
    movsd %xmm6, 232(%rsp)
    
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
    movsd %xmm6, 240(%rsp)
    
    // Compute tau = |b1 - b3|
    movsd 224(%rsp), %xmm5
    movsd 240(%rsp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm11, %xmm11
    movsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    comisd %xmm11, %xmm7
    jge .L_tau_pos
    subsd %xmm5, %xmm5
    movsd %xmm5, %xmm7
.L_tau_pos:
    movsd %xmm7, 248(%rsp)    // tau
    
    // b1 = 1 + tau / (b1 + 1e-36)
    movsd .LC1(%rip), %xmm5
    movsd 224(%rsp), %xmm7
    addsd .LC14(%rip), %xmm7
    movsd 248(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 224(%rsp)
    
    // b2 = 1 + tau / (b2 + 1e-36)
    movsd .LC1(%rip), %xmm5
    movsd 232(%rsp), %xmm7
    addsd .LC14(%rip), %xmm7
    movsd 248(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 232(%rsp)
    
    // b3 = 1 + tau / (b3 + 1e-36)
    movsd .LC1(%rip), %xmm5
    movsd 240(%rsp), %xmm7
    addsd .LC14(%rip), %xmm7
    movsd 248(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 240(%rsp)
    
    // w1_p = 0.1 * b1, w2_p = 0.6 * b2, w3_p = 0.3 * b3
    movsd 224(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    movsd 232(%rsp), %xmm6
    mulsd .LC6(%rip), %xmm6
    movsd 240(%rsp), %xmm7
    mulsd .LC7(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 256(%rsp)    // sum_p
    
    // w1_m = 0.3 * b1, w2_m = 0.6 * b2, w3_m = 0.1 * b3
    movsd 224(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    movsd 232(%rsp), %xmm6
    mulsd .LC6(%rip), %xmm6
    movsd 240(%rsp), %xmm7
    mulsd .LC5(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 264(%rsp)    // sum_m
    
    // up = (w1/sum_p)*cp1 + (w2/sum_p)*cp2 + (w3/sum_p)*cp3
    movsd 224(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    divsd 256(%rsp), %xmm5
    movsd 176(%rsp), %xmm9
    mulsd %xmm5, %xmm9
    
    movsd 232(%rsp), %xmm5
    mulsd .LC6(%rip), %xmm5
    divsd 256(%rsp), %xmm5
    movsd 184(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    
    movsd 240(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    divsd 256(%rsp), %xmm5
    movsd 192(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    movsd %xmm9, 272(%rsp)    // up
    
    // um = (w1/sum_m)*cm1 + (w2/sum_m)*cm2 + (w3/sum_m)*cm3
    movsd 224(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    divsd 264(%rsp), %xmm5
    movsd 200(%rsp), %xmm9
    mulsd %xmm5, %xmm9
    
    movsd 232(%rsp), %xmm5
    mulsd .LC6(%rip), %xmm5
    divsd 264(%rsp), %xmm5
    movsd 208(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    
    movsd 240(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    divsd 264(%rsp), %xmm5
    movsd 216(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm9
    movsd %xmm9, 280(%rsp)    // um
    
    // Apply flattening
    movsd 280(%rsp), %xmm5
    movsd 128(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .LC1(%rip), %xmm7
    subsd 128(%rsp), %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 280(%rsp)
    
    movsd 272(%rsp), %xmm5
    movsd 128(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .LC1(%rip), %xmm7
    subsd 128(%rsp), %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 272(%rsp)
    
    // Check monotonicity: (up - s2) * (s2 - um) <= 0
    movsd 272(%rsp), %xmm5
    subsd 152(%rsp), %xmm5
    movsd 152(%rsp), %xmm6
    movsd 280(%rsp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm5
    comisd .LC0(%rip), %xmm5
    jg .L_not_monotone
    
    movsd 280(%rsp), %xmm5
    movsd %xmm5, 32(%rsp,%r9,8)
    movsd 272(%rsp), %xmm5
    movsd %xmm5, 88(%rsp,%r9,8)
    jmp .L_reconstruct_next
    
.L_not_monotone:
    movsd 152(%rsp), %xmm5
    movsd %xmm5, 32(%rsp,%r9,8)
    movsd %xmm5, 88(%rsp,%r9,8)
    
.L_reconstruct_next:
    inc %r9
    jmp .L_reconstruct_loop
    
.L_reconstruct_done:
    // Apply density/pressure floors
    movsd 8(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qm_dens_ok
    movsd %xmm0, 32(%rsp)
.L_qm_dens_ok:
    
    movsd 16(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qm_pres_ok
    movsd %xmm0, 56(%rsp)
.L_qm_pres_ok:
    
    movsd 8(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qp_dens_ok
    movsd %xmm0, 88(%rsp)
.L_qp_dens_ok:
    
    movsd 16(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qp_pres_ok
    movsd %xmm0, 112(%rsp)
.L_qp_pres_ok:
    
    cmp $0, %r8
    jl .L_skip_riemann
    
    // Compute conserved variables and fluxes for prevp (stored at offset 144)
    movsd 144(%rsp), %xmm0    // prevp[DENS]
    movsd 152(%rsp), %xmm1    // prevp[VELX]
    movsd 160(%rsp), %xmm2    // prevp[VELY]
    movsd 168(%rsp), %xmm3    // prevp[VELZ]
    movsd 176(%rsp), %xmm4    // prevp[PRES]
    
    movsd %xmm0, 320(%rsp)
    movsd %xmm1, 328(%rsp)
    movsd %xmm2, 336(%rsp)
    movsd %xmm3, 344(%rsp)
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    mulsd .LC20(%rip), %xmm7
    mulsd %xmm5, %xmm7
    movsd 184(%rsp), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, 352(%rsp)
    
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    
    // Compute conserved variables and fluxes for qm (qm is at offset 32)
    movsd 32(%rsp), %xmm0     // qm[DENS]
    movsd 40(%rsp), %xmm1     // qm[VELX]
    movsd 48(%rsp), %xmm2     // qm[VELY]
    movsd 56(%rsp), %xmm3     // qm[VELZ]
    movsd 64(%rsp), %xmm4     // qm[PRES]
    
    movsd %xmm0, 368(%rsp)
    movsd %xmm1, 376(%rsp)
    movsd %xmm2, 384(%rsp)
    movsd %xmm3, 392(%rsp)
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm7
    mulsd .LC20(%rip), %xmm7
    mulsd %xmm5, %xmm7
    movsd 72(%rsp), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, 400(%rsp)
    
    movsd 376(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)
    
    // Compute speeds for HLL
    movsd 32(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 40(%rsp), %xmm3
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
    movsd %xmm3, 416(%rsp)    // sl
    
    movsd 32(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 40(%rsp), %xmm3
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
    movsd %xmm3, 424(%rsp)    // sr
    
    movsd 416(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jle .L_no_zeros
    
    mov $0, %r9
.L_set_zero_flux:
    cmp $5, %r9
    jge .L_skip_riemann
    movsd .LC0(%rip), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r9
    jmp .L_set_zero_flux
    
.L_no_zeros:
    movsd 424(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jge .L_do_riemann
    
    mov $0, %r9
.L_set_zero_flux2:
    cmp $5, %r9
    jge .L_skip_riemann
    movsd .LC0(%rip), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r9
    jmp .L_set_zero_flux2
    
.L_do_riemann:
    // Check if using HLL solver
    mov $0, %r10
    cmp $0, %r15
    je .L_compute_hll
    
    // Check if shock[c] or shock[c+1]
    mov %r8, %rax
    add $1, %rax
    cmp $0, (%r14,%rax,8)
    jne .L_use_hll
    mov %r8, %rax
    cmp $0, (%r14,%rax,8)
    je .L_compute_hll
    
.L_use_hll:
    mov $1, %r10
    
.L_compute_hll:
    // Compute physical fluxes
    movsd 328(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    movsd 320(%rsp,%r9,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd 328(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 336(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    movsd 344(%rsp), %xmm3
    mulsd 328(%rsp), %xmm3
    movsd 352(%rsp), %xmm1
    movsd 176(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 328(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    mov $0, %r9
.L_phys_L:
    cmp $5, %r9
    jge .L_phys_L_done
    movsd 320(%rsp,%r9,8), %xmm0
    movsd 328(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp,%r9,8)
    inc %r9
    jmp .L_phys_L
.L_phys_L_done:
    
    movsd 328(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 328(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 352(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp)
    
    movsd 376(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    movsd 368(%rsp,%r9,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd 376(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 384(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    movsd 392(%rsp), %xmm3
    mulsd 376(%rsp), %xmm3
    movsd 400(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 376(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    mov $0, %r9
.L_phys_R:
    cmp $5, %r9
    jge .L_phys_R_done
    movsd 368(%rsp,%r9,8), %xmm0
    movsd 376(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp,%r9,8)
    inc %r9
    jmp .L_phys_R
.L_phys_R_done:
    
    movsd 376(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 376(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 400(%rsp), %xmm0
    movsd 376(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)
    
    cmp $0, %r10
    jne .L_apply_hll
    
    movsd 416(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jg .L_sol_left
    
    movsd 424(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jl .L_sol_right
    
    // HLL average
    movsd 424(%rsp), %xmm0
    movsd 416(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 464(%rsp)
    
    mov $0, %r9
.L_hll_avg:
    cmp $5, %r9
    jge .L_skip_riemann
    
    movsd 424(%rsp), %xmm0
    movsd 432(%rsp,%r9,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm2
    movsd 456(%rsp,%r9,8), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 464(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    movsd 424(%rsp), %xmm2
    movsd 416(%rsp), %xmm1
    movsd 368(%rsp,%r9,8), %xmm3
    movsd 320(%rsp,%r9,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    
    movsd 464(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    
    inc %r9
    jmp .L_hll_avg
    
.L_apply_hll:
    // Use HLL solver
    movsd 424(%rsp), %xmm0
    movsd 416(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 464(%rsp)
    
    mov $0, %r9
.L_hll_avg2:
    cmp $5, %r9
    jge .L_skip_riemann
    
    movsd 424(%rsp), %xmm0
    movsd 432(%rsp,%r9,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd 416(%rsp), %xmm2
    movsd 456(%rsp,%r9,8), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 464(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    movsd 424(%rsp), %xmm2
    movsd 416(%rsp), %xmm1
    movsd 368(%rsp,%r9,8), %xmm3
    movsd 320(%rsp,%r9,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    
    movsd 464(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    
    inc %r9
    jmp .L_hll_avg2
    
.L_sol_left:
    mov $0, %r9
.L_sol_left_loop:
    cmp $5, %r9
    jge .L_skip_riemann
    movsd 432(%rsp,%r9,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r9
    jmp .L_sol_left_loop
    
.L_sol_right:
    mov $0, %r9
.L_sol_right_loop:
    cmp $5, %r9
    jge .L_skip_riemann
    movsd 456(%rsp,%r9,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r9
    jmp .L_sol_right_loop
    
.L_skip_riemann:
    // Handle viscosity
    movsd 24(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    je .L_skip_visc
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm1
    movsd 32(%rsp), %xmm2
    subsd %xmm2, %xmm1
    
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm1
    jle .L_visc_d_zero
    mulsd 24(%rsp), %xmm1
    jmp .L_visc_d_ready
    
.L_visc_d_zero:
    xorpd %xmm1, %xmm1
    
.L_visc_d_ready:
    movsd %xmm1, 472(%rsp)
    
    movsd (%rax), %xmm2
    movsd 8(%rax), %xmm3
    movsd 16(%rax), %xmm4
    movsd 24(%rax), %xmm5
    movsd 32(%rax), %xmm6
    
    movsd %xmm2, 480(%rsp)
    movsd %xmm3, 488(%rsp)
    movsd %xmm4, 496(%rsp)
    movsd %xmm5, 504(%rsp)
    
    movsd %xmm2, %xmm0
    movsd %xmm0, 512(%rsp)
    movsd %xmm2, %xmm0
    movsd 488(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 520(%rsp)
    
    movsd %xmm2, %xmm0
    movsd 496(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 528(%rsp)
    
    movsd %xmm2, %xmm0
    movsd 504(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 536(%rsp)
    
    movsd .LC20(%rip), %xmm0
    movsd %xmm2, %xmm1
    movsd 488(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 496(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 504(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm6, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 544(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)
    movsd 32(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 560(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 568(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 576(%rsp)
    
    movsd .LC20(%rip), %xmm0
    movsd 32(%rsp), %xmm1
    movsd 40(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 48(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 56(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd 72(%rsp), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 584(%rsp)
    
    mov $0, %r9
.L_add_visc:
    cmp $5, %r9
    jge .L_skip_visc
    
    movsd 472(%rsp), %xmm0
    movsd 512(%rsp,%r9,8), %xmm1
    movsd 552(%rsp,%r9,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    add %rbx, %rax
    sub $40, %rbx
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    add $8, %rbx
    
    inc %r9
    jmp .L_add_visc
    
.L_skip_visc:
    // Copy qp to prevp
    mov $0, %r9
.L_copy_qp:
    cmp $7, %r9
    jge .L_copy_done
    movsd 88(%rsp,%r9,8), %xmm0
    movsd %xmm0, 144(%rsp,%r9,8)
    inc %r9
    jmp .L_copy_qp
    
.L_copy_done:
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
