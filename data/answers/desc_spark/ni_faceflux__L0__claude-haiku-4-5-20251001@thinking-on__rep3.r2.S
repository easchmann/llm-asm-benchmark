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
.LC13: .double 1.0833333333333333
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
    sub $560, %rsp
    
    mov %r8, %r12
    mov %rdi, %r13
    mov %rsi, %r14
    mov %rdx, %r15
    
    movsd %xmm0, 200(%rsp)
    movsd %xmm1, 208(%rsp)
    movsd %xmm2, 216(%rsp)
    movsd %xmm3, 224(%rsp)
    mov %rcx, %rbx
    
    mov $-1, %r8
    
.L_main_loop:
    cmp %r13, %r8
    jg .L_main_loop_end
    
    movsd .LC1(%rip), %xmm4
    
    mov $0, %r9
    
.L_reconstruct_loop:
    cmp $7, %r9
    jge .L_reconstruct_done
    
    mov %r8, %r10
    add $1, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm5
    
    mov %r8, %r10
    add $2, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm6
    
    mov %r8, %r10
    add $3, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm7
    
    mov %r8, %r10
    add $4, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm8
    
    mov %r8, %r10
    add $5, %r10
    imul $56, %r10
    add %r14, %r10
    movsd (%r10,%r9,8), %xmm9
    
    movsd %xmm5, %xmm10
    addsd %xmm10, %xmm10
    movsd %xmm6, %xmm11
    mulsd .LC3(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC4(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .LC5(%rip), %xmm10
    movsd %xmm10, 232(%rsp)
    
    movsd %xmm6, %xmm10
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .LC5(%rip), %xmm10
    movsd %xmm10, 240(%rsp)
    
    movsd %xmm7, %xmm10
    addsd %xmm10, %xmm10
    movsd %xmm8, %xmm11
    mulsd .LC6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    subsd %xmm11, %xmm10
    divsd .LC5(%rip), %xmm10
    movsd %xmm10, 248(%rsp)
    
    movsd %xmm5, %xmm10
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    movsd %xmm6, %xmm11
    mulsd .LC6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .LC5(%rip), %xmm10
    movsd %xmm10, 256(%rsp)
    
    movsd %xmm6, %xmm10
    addsd %xmm10, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    subsd %xmm11, %xmm10
    divsd .LC5(%rip), %xmm10
    movsd %xmm10, 264(%rsp)
    
    movsd %xmm7, %xmm10
    mulsd .LC4(%rip), %xmm10
    movsd %xmm8, %xmm11
    mulsd .LC3(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .LC5(%rip), %xmm10
    movsd %xmm10, 272(%rsp)
    
    movsd %xmm5, %xmm10
    addsd %xmm10, %xmm10
    mulsd %xmm6, %xmm10
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm10, %xmm11
    mulsd %xmm10, %xmm11
    mulsd .LC8(%rip), %xmm11
    divsd .LC9(%rip), %xmm11
    
    movsd %xmm5, %xmm10
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm10
    movsd %xmm7, %xmm6
    mulsd .LC2(%rip), %xmm6
    addsd %xmm6, %xmm10
    mulsd .LC2(%rip), %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    mulsd .LC14(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, 280(%rsp)
    
    movsd %xmm6, %xmm10
    addsd %xmm10, %xmm10
    mulsd %xmm7, %xmm10
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm10, %xmm11
    mulsd %xmm10, %xmm11
    mulsd .LC8(%rip), %xmm11
    divsd .LC9(%rip), %xmm11
    
    movsd %xmm6, %xmm10
    subsd %xmm8, %xmm10
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    mulsd .LC7(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, 288(%rsp)
    
    movsd %xmm7, %xmm10
    addsd %xmm10, %xmm10
    mulsd %xmm8, %xmm10
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm10, %xmm11
    mulsd %xmm10, %xmm11
    mulsd .LC8(%rip), %xmm11
    divsd .LC9(%rip), %xmm11
    
    movsd %xmm7, %xmm10
    mulsd .LC2(%rip), %xmm10
    movsd %xmm8, %xmm12
    mulsd .LC2(%rip), %xmm12
    subsd %xmm12, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    mulsd .LC14(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, 296(%rsp)
    
    movsd 280(%rsp), %xmm10
    movsd 296(%rsp), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm10, 304(%rsp)
    
    xorpd %xmm11, %xmm11
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    subsd %xmm10, %xmm11
    comisd %xmm11, %xmm10
    jl .L_tau_neg
    movsd %xmm11, %xmm10
.L_tau_neg:
    movsd .LC_neg_one(%rip), %xmm0
    mulsd %xmm0, %xmm10
    movsd %xmm10, 304(%rsp)
    
    movsd 280(%rsp), %xmm10
    movsd .LC15(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd 304(%rsp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC1(%rip), %xmm11
    movsd %xmm11, 312(%rsp)
    
    movsd 288(%rsp), %xmm10
    movsd .LC15(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd 304(%rsp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC1(%rip), %xmm11
    movsd %xmm11, 320(%rsp)
    
    movsd 296(%rsp), %xmm10
    movsd .LC15(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd 304(%rsp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC1(%rip), %xmm11
    movsd %xmm11, 328(%rsp)
    
    movsd 312(%rsp), %xmm10
    mulsd .LC10(%rip), %xmm10
    movsd %xmm10, 336(%rsp)
    
    movsd 320(%rsp), %xmm10
    mulsd .LC11(%rip), %xmm10
    movsd %xmm10, 344(%rsp)
    
    movsd 328(%rsp), %xmm10
    mulsd .LC12(%rip), %xmm10
    movsd %xmm10, 352(%rsp)
    
    movsd 336(%rsp), %xmm10
    addsd 344(%rsp), %xmm10
    addsd 352(%rsp), %xmm10
    movsd %xmm10, 360(%rsp)
    
    movsd 336(%rsp), %xmm10
    divsd 360(%rsp), %xmm10
    mulsd 232(%rsp), %xmm10
    movsd 344(%rsp), %xmm11
    divsd 360(%rsp), %xmm11
    mulsd 240(%rsp), %xmm11
    addsd %xmm11, %xmm10
    movsd 352(%rsp), %xmm11
    divsd 360(%rsp), %xmm11
    mulsd 248(%rsp), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 368(%rsp)
    
    movsd 312(%rsp), %xmm10
    mulsd .LC12(%rip), %xmm10
    movsd %xmm10, 336(%rsp)
    
    movsd 320(%rsp), %xmm10
    mulsd .LC11(%rip), %xmm10
    movsd %xmm10, 344(%rsp)
    
    movsd 328(%rsp), %xmm10
    mulsd .LC10(%rip), %xmm10
    movsd %xmm10, 352(%rsp)
    
    movsd 336(%rsp), %xmm10
    addsd 344(%rsp), %xmm10
    addsd 352(%rsp), %xmm10
    movsd %xmm10, 360(%rsp)
    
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
    movsd %xmm10, 376(%rsp)
    
    movsd 376(%rsp), %xmm10
    mulsd %xmm4, %xmm10
    movsd .LC1(%rip), %xmm11
    subsd %xmm4, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 376(%rsp)
    
    movsd 368(%rsp), %xmm10
    mulsd %xmm4, %xmm10
    movsd .LC1(%rip), %xmm11
    subsd %xmm4, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 368(%rsp)
    
    movsd 368(%rsp), %xmm10
    subsd %xmm7, %xmm10
    movsd 376(%rsp), %xmm11
    movsd %xmm7, %xmm12
    subsd %xmm11, %xmm12
    mulsd %xmm12, %xmm10
    comisd .LC0(%rip), %xmm10
    jle .L_set_to_s2
    
    movsd 376(%rsp), %xmm10
    movsd %xmm10, 56(%rsp,%r9,8)
    movsd 368(%rsp), %xmm10
    movsd %xmm10, 112(%rsp,%r9,8)
    jmp .L_skip_set_s2
    
.L_set_to_s2:
    movsd %xmm7, 56(%rsp,%r9,8)
    movsd %xmm7, 112(%rsp,%r9,8)
    
.L_skip_set_s2:
    inc %r9
    jmp .L_reconstruct_loop
    
.L_reconstruct_done:
    
    movsd 208(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qm_dens_ok
    movsd %xmm0, 56(%rsp)
.L_qm_dens_ok:
    
    movsd 216(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qm_pres_ok
    movsd %xmm0, 88(%rsp)
.L_qm_pres_ok:
    
    movsd 208(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qp_dens_ok
    movsd %xmm0, 112(%rsp)
.L_qp_dens_ok:
    
    movsd 216(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jae .L_qp_pres_ok
    movsd %xmm0, 144(%rsp)
.L_qp_pres_ok:
    
    cmp $0, %r8
    jl .L_skip_riemann
    
    movsd 224(%rsp), %xmm0
    comisd .LC0(%rip), %xmm0
    je .L_skip_visc_check
    
    mov %r8, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    add %r14, %r10
    
    movsd (%r10), %xmm1
    movsd 56(%rsp), %xmm2
    subsd %xmm2, %xmm1
    
    xorpd %xmm2, %xmm2
    comisd %xmm1, %xmm2
    jae .L_d_is_zero
    mulsd 224(%rsp), %xmm1
    jmp .L_d_ready
    
.L_d_is_zero:
    xorpd %xmm1, %xmm1
    
.L_d_ready:
.L_skip_visc_check:
    
.L_skip_riemann:
    
    mov $0, %r10
.L_copy_qp:
    cmp $7, %r10
    jge .L_next_iter
    movsd 112(%rsp,%r10,8), %xmm0
    movsd %xmm0, (%rsp,%r10,8)
    inc %r10
    jmp .L_copy_qp
    
.L_next_iter:
    inc %r8
    jmp .L_main_loop
    
.L_main_loop_end:
    add $560, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
