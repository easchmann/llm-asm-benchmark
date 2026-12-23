.section .rodata
.align 8
.LC0: .double 0.0
.LC1: .double 1.0
.LC2: .double 2.0
.LC3: .double -7.0
.LC4: .double 11.0
.LC5: .double 6.0
.LC6: .double 5.0
.LC7: .double 0.25
.LC8: .double 13.0
.LC9: .double 12.0
.LC10: .double 0.1
.LC11: .double 0.6
.LC12: .double 0.3
.LC14: .double 0.0625
.LC15: .double 1e-36
.LC16: .double 1e-99
.LC17: .double 0.85
.LC18: .double 0.10
.LC19: .double 0.75
.LC20: .double 0.50
.LC21: .double 0.5
.LC_neg_one: .double -1.0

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
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov 48(%rbp), %rbx
    
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    
    mov $-1, %r8
    
.L_main_loop:
    cmp %r12, %r8
    jg .L_main_loop_end
    
    lea 32(%rsp), %rax
    mov $0, %rcx
.L_zero_qm:
    cmp $7, %rcx
    jge .L_zero_qm_done
    movsd .LC0(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    inc %rcx
    jmp .L_zero_qm
.L_zero_qm_done:
    
    lea 88(%rsp), %rax
    mov $0, %rcx
.L_zero_qp:
    cmp $7, %rcx
    jge .L_zero_qp_done
    movsd .LC0(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    inc %rcx
    jmp .L_zero_qp
.L_zero_qp_done:
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    
    mov %r8, %rcx
    add $2, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    
    mov %r8, %rdx
    sub $1, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx
    
    mov %r8, %r9
    add $1, %r9
    add $3, %r9
    imul $56, %r9
    add %r13, %r9
    
    movsd 40(%rax), %xmm0
    movsd 40(%rcx), %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%rdx), %xmm1
    movsd 40(%r9), %xmm2
    subsd %xmm2, %xmm1
    
    movsd %xmm0, %xmm2
    comisd .LC0(%rip), %xmm2
    jge .L_dp_pos
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
.L_dp_pos:
    movsd %xmm1, %xmm3
    comisd .LC0(%rip), %xmm3
    jge .L_dp2_pos
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
.L_dp2_pos:
    
    comisd .LC16(%rip), %xmm3
    movsd .LC16(%rip), %xmm4
    cmova %xmm3, %xmm4
    divsd %xmm4, %xmm2
    
    movsd 32(%rax), %xmm3
    movsd 160(%rax), %xmm4
    mulsd %xmm3, %xmm4
    divsd %xmm4, %xmm0
    
    movsd .LC17(%rip), %xmm3
    subsd %xmm2, %xmm3
    movsd .LC18(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd .LC1(%rip), %xmm4
    comisd %xmm4, %xmm3
    movsd %xmm3, %xmm5
    cmova %xmm4, %xmm5
    movsd .LC0(%rip), %xmm4
    comisd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    cmovae %xmm4, %xmm6
    
    movsd .LC1(%rip), %xmm3
    movsd 8(%rax), %xmm4
    movsd 64(%rax), %xmm5
    comisd %xmm5, %xmm4
    jge .L_no_flatten
    
    movsd .LC19(%rip), %xmm4
    movsd 0(%rax), %xmm5
    movsd 32(%rax), %xmm7
    divsd %xmm7, %xmm5
    subsd %xmm5, %xmm4
    movsd .LC20(%rip), %xmm5
    divsd %xmm5, %xmm4
    movsd .LC1(%rip), %xmm5
    comisd %xmm5, %xmm4
    movsd %xmm4, %xmm7
    cmova %xmm5, %xmm7
    comisd %xmm6, %xmm7
    movsd %xmm7, %xmm4
    cmova %xmm7, %xmm4
    movsd %xmm6, %xmm3
    comisd .LC0(%rip), %xmm4
    cmovae %xmm4, %xmm3
    
.L_no_flatten:
    movsd .LC1(%rip), %xmm4
    comisd %xmm4, %xmm3
    movsd %xmm3, %xmm5
    cmova %xmm4, %xmm5
    movsd %xmm5, 128(%rsp)
    
    mov $0, %r9
.L_reconstruct_loop:
    cmp $7, %r9
    jge .L_reconstruct_done
    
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
    
    movsd %xmm0, 136(%rsp)
    movsd %xmm1, 144(%rsp)
    movsd %xmm2, 152(%rsp)
    movsd %xmm3, 160(%rsp)
    movsd %xmm4, 168(%rsp)
    
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC3(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC4(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC5(%rip), %xmm5
    movsd %xmm5, 176(%rsp)
    
    movsd %xmm1, %xmm5
    movsd .LC_neg_one(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC5(%rip), %xmm5
    movsd %xmm5, 184(%rsp)
    
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    divsd .LC5(%rip), %xmm5
    movsd %xmm5, 192(%rsp)
    
    movsd %xmm0, %xmm5
    movsd .LC_neg_one(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC5(%rip), %xmm5
    movsd %xmm5, 200(%rsp)
    
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    divsd .LC5(%rip), %xmm5
    movsd %xmm5, 208(%rsp)
    
    movsd %xmm2, %xmm5
    mulsd .LC4(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC3(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC5(%rip), %xmm5
    movsd %xmm5, 216(%rsp)
    
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC8(%rip), %xmm6
    divsd .LC9(%rip), %xmm6
    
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
    mulsd .LC14(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 224(%rsp)
    
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC8(%rip), %xmm6
    divsd .LC9(%rip), %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC7(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 232(%rsp)
    
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC8(%rip), %xmm6
    divsd .LC9(%rip), %xmm6
    
    movsd %xmm2, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd .LC2(%rip), %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC14(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 240(%rsp)
    
    movsd 224(%rsp), %xmm5
    movsd 240(%rsp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    comisd .LC0(%rip), %xmm6
    jge .L_tau_ok
    subsd %xmm5, %xmm5
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
.L_tau_ok:
    movsd .LC1(%rip), %xmm5
    movsd 224(%rsp), %xmm7
    addsd .LC15(%rip), %xmm7
    divsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 248(%rsp)
    
    movsd .LC1(%rip), %xmm5
    movsd 232(%rsp), %xmm7
    addsd .LC15(%rip), %xmm7
    movsd 224(%rsp), %xmm8
    movsd 240(%rsp), %xmm9
    subsd %xmm9, %xmm8
    comisd .LC0(%rip), %xmm8
    jge .L_tau2_ok
    subsd %xmm8, %xmm8
    subsd 224(%rsp), %xmm8
    addsd 240(%rsp), %xmm8
.L_tau2_ok:
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 256(%rsp)
    
    movsd .LC1(%rip), %xmm5
    movsd 240(%rsp), %xmm7
    addsd .LC15(%rip), %xmm7
    movsd 224(%rsp), %xmm8
    movsd 240(%rsp), %xmm9
    subsd %xmm9, %xmm8
    comisd .LC0(%rip), %xmm8
    jge .L_tau3_ok
    subsd %xmm8, %xmm8
    subsd 224(%rsp), %xmm8
    addsd 240(%rsp), %xmm8
.L_tau3_ok:
    divsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, 264(%rsp)
    
    movsd 248(%rsp), %xmm5
    mulsd .LC10(%rip), %xmm5
    movsd 256(%rsp), %xmm6
    mulsd .LC11(%rip), %xmm6
    movsd 264(%rsp), %xmm7
    mulsd .LC12(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 272(%rsp)
    
    movsd 248(%rsp), %xmm5
    mulsd .LC12(%rip), %xmm5
    movsd 256(%rsp), %xmm6
    mulsd .LC11(%rip), %xmm6
    movsd 264(%rsp), %xmm7
    mulsd .LC10(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 280(%rsp)
    
    movsd 248(%rsp), %xmm5
    mulsd .LC10(%rip), %xmm5
    movsd 256(%rsp), %xmm6
    mulsd .LC11(%rip), %xmm6
    movsd 264(%rsp), %xmm7
    mulsd .LC12(%rip), %xmm7
    movsd 176(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    divsd 272(%rsp), %xmm8
    movsd 184(%rsp), %xmm9
    mulsd %xmm6, %xmm9
    divsd 272(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd 192(%rsp), %xmm9
    mulsd %xmm7, %xmm9
    divsd 272(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 288(%rsp)
    
    movsd 248(%rsp), %xmm5
    mulsd .LC12(%rip), %xmm5
    movsd 256(%rsp), %xmm6
    mulsd .LC11(%rip), %xmm6
    movsd 264(%rsp), %xmm7
    mulsd .LC10(%rip), %xmm7
    movsd 200(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    divsd 280(%rsp), %xmm8
    movsd 208(%rsp), %xmm9
    mulsd %xmm6, %xmm9
    divsd 280(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd 216(%rsp), %xmm9
    mulsd %xmm7, %xmm9
    divsd 280(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 296(%rsp)
    
    movsd 296(%rsp), %xmm5
    movsd 128(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .LC1(%rip), %xmm6
    subsd 128(%rsp), %xmm6
    movsd 152(%rsp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 296(%rsp)
    
    movsd 288(%rsp), %xmm5
    movsd 128(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .LC1(%rip), %xmm6
    subsd 128(%rsp), %xmm6
    movsd 152(%rsp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 288(%rsp)
    
    movsd 288(%rsp), %xmm5
    subsd 152(%rsp), %xmm5
    movsd 296(%rsp), %xmm6
    movsd 152(%rsp), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm7, %xmm5
    comisd .LC0(%rip), %xmm5
    jle .L_set_to_mid
    
    movsd 296(%rsp), %xmm5
    movsd %xmm5, 32(%rsp,%r9,8)
    movsd 288(%rsp), %xmm5
    movsd %xmm5, 88(%rsp,%r9,8)
    jmp .L_skip_set_mid
    
.L_set_to_mid:
    movsd 152(%rsp), %xmm5
    movsd %xmm5, 32(%rsp,%r9,8)
    movsd 152(%rsp), %xmm5
    movsd %xmm5, 88(%rsp,%r9,8)
    
.L_skip_set_mid:
    inc %r9
    jmp .L_reconstruct_loop
    
.L_reconstruct_done:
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
    
    lea 144(%rsp), %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    
    movsd %xmm0, 320(%rsp)
    movsd %xmm0, %xmm0
    movsd %xmm1, 328(%rsp)
    movsd %xmm0, %xmm1
    mulsd 328(%rsp), %xmm1
    movsd %xmm1, 336(%rsp)
    
    movsd %xmm0, %xmm1
    movsd %xmm2, 344(%rsp)
    movsd %xmm0, %xmm2
    mulsd 344(%rsp), %xmm2
    movsd %xmm2, 352(%rsp)
    
    movsd %xmm0, %xmm2
    movsd %xmm3, 360(%rsp)
    movsd %xmm0, %xmm3
    mulsd 360(%rsp), %xmm3
    movsd %xmm3, 368(%rsp)
    
    movsd .LC21(%rip), %xmm0
    movsd 320(%rsp), %xmm3
    movsd 328(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    movsd 344(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 360(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm5, %xmm3
    mulsd %xmm0, %xmm3
    movsd 48(%rax), %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm3, 376(%rsp)
    
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    
    lea 32(%rsp), %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    
    movsd %xmm0, 392(%rsp)
    movsd %xmm0, %xmm0
    movsd %xmm1, 400(%rsp)
    movsd %xmm0, %xmm1
    mulsd 400(%rsp), %xmm1
    movsd %xmm1, 408(%rsp)
    
    movsd %xmm0, %xmm1
    movsd %xmm2, 416(%rsp)
    movsd %xmm0, %xmm2
    mulsd 416(%rsp), %xmm2
    movsd %xmm2, 424(%rsp)
    
    movsd %xmm0, %xmm2
    movsd %xmm3, 432(%rsp)
    movsd %xmm0, %xmm3
    mulsd 432(%rsp), %xmm3
    movsd %xmm3, 440(%rsp)
    
    movsd .LC21(%rip), %xmm0
    movsd 392(%rsp), %xmm3
    movsd 400(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    movsd 416(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 432(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm5, %xmm3
    mulsd %xmm0, %xmm3
    movsd 56(%rax), %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm3, 448(%rsp)
    
    movsd 400(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 40(%rsp), %xmm3
    subsd %xmm2, %xmm3
    movsd 40(%rsp), %xmm4
    movsd 72(%rsp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 160(%rsp), %xmm7
    subsd %xmm6, %xmm7
    comisd %xmm7, %xmm3
    movsd %xmm3, %xmm8
    cmova %xmm7, %xmm8
    movsd %xmm8, 464(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd 40(%rsp), %xmm3
    addsd %xmm2, %xmm3
    movsd 40(%rsp), %xmm4
    movsd 72(%rsp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 160(%rsp), %xmm7
    addsd %xmm6, %xmm7
    comisd %xmm3, %xmm7
    movsd %xmm3, %xmm8
    cmova %xmm7, %xmm8
    movsd %xmm8, 472(%rsp)
    
    movsd 464(%rsp), %xmm0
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
    movsd 472(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jge .L_do_hll
    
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
    
.L_do_hll:
    movsd 40(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    movsd (%rsp), %xmm2
    
    lea 384(%rsp), %rax
    mov $0, %r9
.L_phys_cons_L:
    cmp $5, %r9
    jge .L_phys_cons_L_done
    movsd 320(%rsp,%r9,8), %xmm1
    movsd %xmm1, 384(%rsp,%r9,8)
    mulsd %xmm0, 384(%rsp,%r9,8)
    inc %r9
    jmp .L_phys_cons_L
.L_phys_cons_L_done:
    
    movsd 328(%rsp), %xmm1
    movsd 40(%rsp), %xmm2
    movsd 40(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    
    movsd 40(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 40(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 376(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 40(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 320(%rsp)
    
    lea 456(%rsp), %rax
    mov $0, %r9
.L_phys_cons_R:
    cmp $5, %r9
    jge .L_phys_cons_R_done
    movsd 392(%rsp,%r9,8), %xmm1
    movsd %xmm1, 456(%rsp,%r9,8)
    movsd 400(%rsp), %xmm2
    mulsd %xmm2, 456(%rsp,%r9,8)
    inc %r9
    jmp .L_phys_cons_R
.L_phys_cons_R_done:
    
    movsd 400(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 400(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 448(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd 400(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 392(%rsp)
    
    movsd 464(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jg .L_hll_left
    
    movsd 472(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    jl .L_hll_right
    
    movsd 472(%rsp), %xmm0
    movsd 464(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 480(%rsp)
    
    mov $0, %r9
.L_hll_avg:
    cmp $5, %r9
    jge .L_skip_riemann
    
    movsd 472(%rsp), %xmm0
    movsd 384(%rsp,%r9,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd 464(%rsp), %xmm1
    movsd 456(%rsp,%r9,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd 480(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    movsd 472(%rsp), %xmm2
    movsd 464(%rsp), %xmm1
    movsd 408(%rsp,%r9,8), %xmm3
    movsd 376(%rsp,%r9,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    
    movsd 480(%rsp), %xmm2
    divsd %xmm2, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    
    inc %r9
    jmp .L_hll_avg
    
.L_hll_left:
    mov $0, %r9
.L_hll_L_loop:
    cmp $5, %r9
    jge .L_skip_riemann
    movsd 384(%rsp,%r9,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r9
    jmp .L_hll_L_loop
    
.L_hll_right:
    mov $0, %r9
.L_hll_R_loop:
    cmp $5, %r9
    jge .L_skip_riemann
    movsd 456(%rsp,%r9,8), %xmm0
    mov %r8, %rax
    imul $5, %rax
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rbx
    inc %r9
    jmp .L_hll_R_loop
    
.L_skip_riemann:
    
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
    
    comisd .LC0(%rip), %xmm1
    jbe .L_visc_d_zero
    mulsd 24(%rsp), %xmm1
    jmp .L_visc_d_ready
    
.L_visc_d_zero:
    xorpd %xmm1, %xmm1
    
.L_visc_d_ready:
    movsd %xmm1, 480(%rsp)
    
    movsd (%rax), %xmm2
    movsd 8(%rax), %xmm3
    movsd 16(%rax), %xmm4
    movsd 24(%rax), %xmm5
    movsd 32(%rax), %xmm6
    
    movsd %xmm2, 488(%rsp)
    movsd %xmm3, 496(%rsp)
    movsd %xmm4, 504(%rsp)
    movsd %xmm5, 512(%rsp)
    
    movsd %xmm2, %xmm0
    movsd %xmm0, 520(%rsp)
    movsd %xmm2, %xmm0
    movsd 496(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 528(%rsp)
    
    movsd %xmm2, %xmm0
    movsd 504(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 536(%rsp)
    
    movsd %xmm2, %xmm0
    movsd 512(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 544(%rsp)
    
    movsd .LC21(%rip), %xmm0
    movsd %xmm2, %xmm1
    movsd 496(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    movsd 504(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 512(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm6, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 552(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 560(%rsp)
    movsd 32(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 568(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 576(%rsp)
    
    movsd 32(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 584(%rsp)
    
    movsd .LC21(%rip), %xmm0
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
    movsd %xmm1, 592(%rsp)
    
    mov $0, %r9
.L_add_visc:
    cmp $5, %r9
    jge .L_skip_visc
    
    movsd 480(%rsp), %xmm0
    movsd 520(%rsp,%r9,8), %xmm1
    movsd 560(%rsp,%r9,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    mov %r8, %rax
    imul $5, %rax
    add %rbx, %rax
    sub 40, %rbx
    movsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    add $8, %rax
    
    inc %r9
    jmp .L_add_visc
    
.L_skip_visc:
    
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
