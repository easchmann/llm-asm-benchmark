/* x86-64 assembly implementation of ni_faceflux */
.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)
    
    mov -8(%rbp), %r12
    mov -16(%rbp), %r13
    mov -24(%rbp), %r14
    
    mov $-1, %r15
    
.loop_start:
    cmp %r12, %r15
    jg .loop_end
    
    mov %r15, %rdi
    call .flattening_impl
    movsd %xmm0, -224(%rbp)
    
    mov %r15, %rdi
    movsd -224(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    call .reconstruct_impl
    
    cmp $0, %r15
    jl .skip_riemann
    
    mov -72(%rbp), %rax
    mov %r15, %rbx
    imul $40, %rbx
    add %rbx, %rax
    mov %rax, -248(%rbp)
    
    lea -120(%rbp), %rdi
    lea -168(%rbp), %rsi
    mov -32(%rbp), %rcx
    mov %r15, %rbx
    add $1, %rbx
    mov (%r14, %rbx, 8), %r8d
    mov (%r14, %r15, 8), %r9d
    or %r8d, %r9d
    and %ecx, %r9d
    movsd -40(%rbp), %xmm0
    mov -248(%rbp), %rax
    call .riemann_impl
    
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_cvisc
    
    mov %r15, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, -264(%rbp)
    
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, -272(%rbp)
    
    mov -264(%rbp), %rax
    movsd 8(%rax), %xmm1
    mov -272(%rbp), %rax
    movsd 8(%rax), %xmm2
    subsd %xmm2, %xmm1
    
    xorpd %xmm2, %xmm2
    movsd -64(%rbp), %xmm0
    comisd %xmm1, %xmm2
    jb .d_positive
    xorpd %xmm1, %xmm1
.d_positive:
    mulsd %xmm1, %xmm0
    
    mov -264(%rbp), %rdi
    lea -280(%rbp), %rsi
    call .cons_impl
    
    mov -272(%rbp), %rdi
    lea -312(%rbp), %rsi
    call .cons_impl
    
    mov -248(%rbp), %r8
    lea -280(%rbp), %r9
    lea -312(%rbp), %r10
    
    mov $0, %r11
.visc_loop:
    cmp $5, %r11
    jge .skip_cvisc
    
    mov %r11, %rax
    imul $8, %rax
    movsd (%r9, %rax, 1), %xmm1
    movsd (%r10, %rax, 1), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8, %rax, 1), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rax, 1)
    
    inc %r11
    jmp .visc_loop
    
.skip_cvisc:
.skip_riemann:
    
    lea -120(%rbp), %rdi
    lea -216(%rbp), %rsi
    mov $0, %rcx
.copy_loop:
    cmp $7, %rcx
    jge .copy_done
    mov %rcx, %rax
    imul $8, %rax
    movsd (%rsi, %rax, 1), %xmm0
    movsd %xmm0, (%rdi, %rax, 1)
    inc %rcx
    jmp .copy_loop
    
.copy_done:
    inc %r15
    jmp .loop_start
    
.loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.flattening_impl:
    push %rbx
    push %r12
    
    mov %rdi, %r12
    mov -16(%rbp), %rax
    
    mov %r12, %rbx
    add $4, %rbx
    add $3, %rbx
    imul $56, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm0
    
    mov %r12, %rbx
    sub $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm0, %xmm2
    xorpd %xmm1, %xmm1
    comisd %xmm2, %xmm1
    jbe .dp_positive
    xorpd %xmm0, %xmm0
    subsd %xmm2, %xmm0
.dp_positive:
    movsd %xmm0, -288(%rbp)
    
    mov %r12, %rbx
    add $5, %rbx
    add $3, %rbx
    imul $56, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm0
    
    mov %r12, %rbx
    sub $2, %rbx
    add $3, %rbx
    imul $56, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm0, %xmm2
    xorpd %xmm1, %xmm1
    comisd %xmm2, %xmm1
    jbe .dp2_positive
    xorpd %xmm0, %xmm0
    subsd %xmm2, %xmm0
.dp2_positive:
    movsd %xmm0, -296(%rbp)
    
    movsd -296(%rbp), %xmm1
    lea .LC1, %rax
    movsd (%rax), %xmm0
    comisd %xmm0, %xmm1
    jbe .use_tiny_dp2
    movsd %xmm1, %xmm0
.use_tiny_dp2:
    movsd -288(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)
    
    mov %r12, %rbx
    add $3, %rbx
    imul $56, %rbx
    add %rax, %rbx
    movsd 48(%rbx), %xmm0
    movsd 40(%rbx), %xmm1
    mulsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    
    lea .LC2, %rax
    movsd (%rax), %xmm0
    movsd -304(%rbp), %xmm1
    subsd %xmm1, %xmm0
    lea .LC3, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    
    lea .LC4, %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    jbe .a_ok
    movsd %xmm1, %xmm0
.a_ok:
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .a_ok2
    xorpd %xmm0, %xmm0
.a_ok2:
    movsd %xmm0, -320(%rbp)
    
    lea .LC4, %rax
    movsd (%rax), %xmm0
    
    mov %r12, %rbx
    add $4, %rbx
    add $3, %rbx
    imul $56, %rbx
    add -16(%rbp), %rbx
    movsd 8(%rbx), %xmm1
    
    mov %r12, %rbx
    add $3, %rbx
    imul $56, %rbx
    add -16(%rbp), %rbx
    movsd 8(%rbx), %xmm2
    
    comisd %xmm2, %xmm1
    jae .skip_flat_comp
    
    lea .LC5, %rax
    movsd (%rax), %xmm1
    movsd -312(%rbp), %xmm2
    subsd %xmm2, %xmm1
    lea .LC6, %rax
    movsd (%rax), %xmm2
    divsd %xmm2, %xmm1
    
    lea .LC4, %rax
    movsd (%rax), %xmm2
    comisd %xmm2, %xmm1
    jbe .fz_ok
    movsd %xmm2, %xmm1
.fz_ok:
    movsd -320(%rbp), %xmm0
    comisd %xmm1, %xmm0
    ja .use_a
    movsd %xmm1, %xmm0
    jmp .skip_flat_comp
.use_a:
    movsd -320(%rbp), %xmm0
    
.skip_flat_comp:
    lea .LC4, %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    jbe .flat_done
    movsd %xmm1, %xmm0
    
.flat_done:
    pop %r12
    pop %rbx
    ret

.reconstruct_impl:
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12
    movsd %xmm0, -288(%rbp)
    movsd %xmm1, -296(%rbp)
    movsd %xmm2, -304(%rbp)
    
    lea -168(%rbp), %r13
    lea -216(%rbp), %rax
    mov %rax, -312(%rbp)
    
    mov $0, %r8
    
.rec_v_loop:
    cmp $7, %r8
    jge .rec_v_done
    
    mov %r12, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    mov %r8, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx, 1), %xmm0
    
    mov %r12, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx, 1), %xmm1
    
    mov %r12, %rax
    add $3, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx, 1), %xmm2
    
    mov %r12, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx, 1), %xmm3
    
    mov %r12, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx, 1), %xmm4
    
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    lea .LC8, %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    lea .LC9, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    lea .LC10, %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -320(%rbp)
    
    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5
    lea .LC11, %rax
    movsd (%rax), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    lea .LC7, %rax
    movsd (%rax), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    lea .LC10, %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -328(%rbp)
    
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    lea .LC11, %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    lea .LC10, %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -336(%rbp)
    
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    lea .LC11, %rax
    movsd (%rax), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    lea .LC7, %rax
    movsd (%rax), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    lea .LC10, %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -344(%rbp)
    
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    lea .LC11, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm3, %xmm6
    lea .LC10, %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -352(%rbp)
    
    lea .LC9, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    lea .LC8, %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    lea .LC10, %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -360(%rbp)
    
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm0, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm7, -368(%rbp)
    
    lea .LC12, %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm0, %xmm7
    subsd %xmm6, %xmm7
    lea .LC13, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -376(%rbp)
    
    movsd -368(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    lea .LC14, %rax
    movsd (%rax), %xmm6
    mulsd %xmm5, %xmm6
    movsd -376(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    lea .LC15, %rax
    movsd (%rax), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -384(%rbp)
    
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm3, %xmm7
    movsd %xmm7, -368(%rbp)
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, -376(%rbp)
    
    movsd -368(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    lea .LC14, %rax
    movsd (%rax), %xmm6
    mulsd %xmm5, %xmm6
    movsd -376(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    lea .LC15, %rax
    movsd (%rax), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -392(%rbp)
    
    lea .LC7, %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm2, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, -368(%rbp)
    
    lea .LC13, %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    lea .LC12, %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -376(%rbp)
    
    movsd -368(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    lea .LC14, %rax
    movsd (%rax), %xmm6
    mulsd %xmm5, %xmm6
    movsd -376(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    lea .LC15, %rax
    movsd (%rax), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -400(%rbp)
    
    movsd -384(%rbp), %xmm5
    movsd -400(%rbp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6
    jbe .tau_positive
    xorpd %xmm5, %xmm5
    movsd -384(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd -400(%rbp), %xmm6
    addsd %xmm6, %xmm5
.tau_positive:
    movsd %xmm5, -408(%rbp)
    
    movsd -384(%rbp), %xmm5
    lea .LC16, %rax
    movsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    divsd %xmm5, %xmm6
    lea .LC4, %rax
    movsd (%rax), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -384(%rbp)
    
    movsd -392(%rbp), %xmm5
    lea .LC16, %rax
    movsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    divsd %xmm5, %xmm6
    lea .LC4, %rax
    movsd (%rax), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -392(%rbp)
    
    movsd -400(%rbp), %xmm5
    lea .LC16, %rax
    movsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    divsd %xmm5, %xmm6
    lea .LC4, %rax
    movsd (%rax), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -400(%rbp)
    
    lea .LC17, %rax
    movsd (%rax), %xmm5
    movsd -384(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -416(%rbp)
    
    lea .LC18, %rax
    movsd (%rax), %xmm5
    movsd -392(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -424(%rbp)
    
    lea .LC19, %rax
    movsd (%rax), %xmm5
    movsd -400(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -432(%rbp)
    
    movsd -416(%rbp), %xmm5
    addsd -424(%rbp), %xmm5
    addsd -432(%rbp), %xmm5
    movsd %xmm5, -440(%rbp)
    
    movsd -416(%rbp), %xmm5
    movsd -440(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd -320(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -424(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -328(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd -432(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -336(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, -448(%rbp)
    
    lea .LC19, %rax
    movsd (%rax), %xmm5
    movsd -384(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -416(%rbp)
    
    lea .LC18, %rax
    movsd (%rax), %xmm5
    movsd -392(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -424(%rbp)
    
    lea .LC17, %rax
    movsd (%rax), %xmm5
    movsd -400(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -432(%rbp)
    
    movsd -416(%rbp), %xmm5
    addsd -424(%rbp), %xmm5
    addsd -432(%rbp), %xmm5
    movsd %xmm5, -440(%rbp)
    
    movsd -416(%rbp), %xmm5
    movsd -440(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd -344(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -424(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -352(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd -432(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -360(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, -456(%rbp)
    
    movsd -288(%rbp), %xmm5
    movsd -456(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    lea .LC4, %rax
    movsd (%rax), %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -456(%rbp)
    
    movsd -288(%rbp), %xmm5
    movsd -448(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    lea .LC4, %rax
    movsd (%rax), %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -448(%rbp)
    
    movsd -448(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd -456(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6
    ja .no_flat_limit
    
    movsd %xmm2, %xmm5
    movsd %xmm5, -456(%rbp)
    movsd %xmm5, -448(%rbp)
    
.no_flat_limit:
    
    movsd -456(%rbp), %xmm5
    mov %r13, %rax
    mov %r8, %rbx
    imul $8, %rbx
    movsd %xmm5, (%rax, %rbx, 1)
    
    movsd -448(%rbp), %xmm5
    mov -312(%rbp), %rax
    movsd %xmm5, (%rax, %rbx, 1)
    
    inc %r8
    jmp .rec_v_loop
    
.rec_v_done:
    
    mov %r13, %rax
    movsd (%rax), %xmm0
    movsd -296(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qm_dens_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
.qm_dens_ok:
    movsd 40(%rax), %xmm0
    movsd -304(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qm_pres_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, 40(%rax)
.qm_pres_ok:
    
    mov -312(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -296(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qp_dens_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
.qp_dens_ok:
    movsd 40(%rax), %xmm0
    movsd -304(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qp_pres_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, 40(%rax)
.qp_pres_ok:
    
    pop %r13
    pop %r12
    pop %rbx
    ret

.riemann_impl:
    push %rbx
    push %r12
    push %r13
    
    movsd %xmm0, -288(%rbp)
    mov %edx, -292(%rbp)
    mov %rax, -300(%rbp)
    
    mov %rdi, %r12
    mov %rsi, %r13
    
    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    comisd %xmm1, %xmm0
    jbe .l_dens_min
    movsd %xmm1, %xmm0
.l_dens_min:
    movsd 40(%r12), %xmm1
    comisd %xmm1, %xmm0
    jbe .l_pres_min
    movsd %xmm1, %xmm0
.l_pres_min:
    movsd 40(%r13), %xmm1
    comisd %xmm1, %xmm0
    jbe .m_ok
    movsd %xmm1, %xmm0
.m_ok:
    movsd %xmm0, -320(%rbp)
    
    movsd -288(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .m_ok_cont
    
    mov -300(%rbp), %rax
    xorpd %xmm0, %xmm0
    mov $0, %rcx
.zero_flux_loop:
    cmp $5, %rcx
    jge .m_cont_end
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .zero_flux_loop
.m_cont_end:
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.m_ok_cont:
    
    movsd 48(%r12), %xmm0
    movsd 40(%r12), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r12), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -328(%rbp)
    
    movsd 48(%r13), %xmm0
    movsd 40(%r13), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r13), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -336(%rbp)
    
    movsd 8(%r12), %xmm0
    movsd -328(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd 8(%r13), %xmm1
    movsd -336(%rbp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jbe .sl_ok
    movsd %xmm1, %xmm0
.sl_ok:
    movsd %xmm0, -344(%rbp)
    
    movsd 8(%r12), %xmm0
    movsd -328(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r13), %xmm1
    movsd -336(%rbp), %xmm2
    addsd %xmm2, %xmm1
    comisd %xmm0, %xmm1
    jbe .sr_ok
    movsd %xmm1, %xmm0
.sr_ok:
    movsd %xmm0, -352(%rbp)
    
    mov %r12, %rdi
    lea -360(%rbp), %rsi
    call .cons_impl
    
    mov %r13, %rdi
    lea -400(%rbp), %rsi
    call .cons_impl
    
    mov %r12, %rdi
    lea -360(%rbp), %rsi
    lea -440(%rbp), %rdx
    call .phys_impl
    
    mov %r13, %rdi
    lea -400(%rbp), %rsi
    lea -480(%rbp), %rdx
    call .phys_impl
    
    cmp $0, -292(%rbp)
    je .not_hll
    
    movsd -344(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .sl_positive
    
    movsd -352(%rbp), %xmm0
    comisd %xmm0, %xmm1
    ja .sr_negative
    
    movsd -352(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -344(%rbp), %xmm2
    movsd -480(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -352(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -400(%rbp), %xmm4
    movsd -360(%rbp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -352(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, -520(%rbp)
    jmp .hll_rest
    
.sr_negative:
    movsd -480(%rbp), %xmm0
    movsd %xmm0, -520(%rbp)
    jmp .hll_rest
    
.sl_positive:
    movsd -440(%rbp), %xmm0
    movsd %xmm0, -520(%rbp)
    
.hll_rest:
    mov $1, %rcx
.hll_comp_loop:
    cmp $5, %rcx
    jge .hll_done
    
    mov %rcx, %rax
    imul $8, %rax
    
    movsd -344(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .hll_sl_positive
    
    movsd -352(%rbp), %xmm0
    comisd %xmm0, %xmm1
    ja .hll_sr_negative
    
    movsd -352(%rbp), %xmm0
    movsd -440(%rbp, %rax, 1), %xmm1
    mulsd %xmm0, %xmm1
    movsd -344(%rbp), %xmm2
    movsd -480(%rbp, %rax, 1), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -352(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -400(%rbp, %rax, 1), %xmm4
    movsd -360(%rbp, %rax, 1), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -352(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, -520(%rbp, %rax, 1)
    jmp .hll_next_comp
    
.hll_sr_negative:
    movsd -480(%rbp, %rax, 1), %xmm0
    movsd %xmm0, -520(%rbp, %rax, 1)
    jmp .hll_next_comp
    
.hll_sl_positive:
    movsd -440(%rbp, %rax, 1), %xmm0
    movsd %xmm0, -520(%rbp, %rax, 1)
    
.hll_next_comp:
    inc %rcx
    jmp .hll_comp_loop
    
.hll_done:
    jmp .riemann_copy_result
    
.not_hll:
    movsd -344(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .not_hll_sl_neg
    
    mov $0, %rcx
.copy_fl_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -440(%rbp, %rax, 1), %xmm0
    movsd %xmm0, -520(%rbp, %rax, 1)
    inc %rcx
    jmp .copy_fl_loop
    
.not_hll_sl_neg:
    movsd -352(%rbp), %xmm0
    comisd %xmm0, %xmm1
    ja .not_hll_sr_neg
    
    mov $0, %rcx
.copy_fr_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -480(%rbp, %rax, 1), %xmm0
    movsd %xmm0, -520(%rbp, %rax, 1)
    inc %rcx
    jmp .copy_fr_loop
    
.not_hll_sr_neg:
    movsd (%r12), %xmm0
    movsd -344(%rbp), %xmm1
    movsd 8(%r12), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -544(%rbp)
    
    movsd (%r13), %xmm0
    movsd -352(%rbp), %xmm1
    movsd 8(%r13), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -552(%rbp)
    
    movsd -552(%rbp), %xmm0
    movsd 8(%r13), %xmm1
    mulsd %xmm1, %xmm0
    movsd -544(%rbp), %xmm1
    movsd 8(%r12), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%r12), %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%r13), %xmm1
    subsd %xmm1, %xmm0
    movsd -552(%rbp), %xmm1
    movsd -544(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -560(%rbp)
    
    movsd -560(%rbp), %xmm0
    movsd 8(%r12), %xmm1
    subsd %xmm1, %xmm0
    movsd -544(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 40(%r12), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -568(%rbp)
    
    movsd -560(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .contact_negative
    
    mov %r12, %rdi
    lea -360(%rbp), %rsi
    movsd -344(%rbp), %xmm0
    movsd -560(%rbp), %xmm1
    movsd -568(%rbp), %xmm2
    lea -600(%rbp), %rdx
    call .star_impl
    
    mov $0, %rcx
.left_star_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -440(%rbp, %rax, 1), %xmm0
    movsd -344(%rbp), %xmm1
    movsd -600(%rbp, %rax, 1), %xmm2
    movsd -360(%rbp, %rax, 1), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -520(%rbp, %rax, 1)
    inc %rcx
    jmp .left_star_loop
    
.contact_negative:
    mov %r13, %rdi
    lea -400(%rbp), %rsi
    movsd -352(%rbp), %xmm0
    movsd -560(%rbp), %xmm1
    movsd -568(%rbp), %xmm2
    lea -600(%rbp), %rdx
    call .star_impl
    
    mov $0, %rcx
.right_star_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -480(%rbp, %rax, 1), %xmm0
    movsd -352(%rbp), %xmm1
    movsd -600(%rbp, %rax, 1), %xmm2
    movsd -400(%rbp, %rax, 1), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -520(%rbp, %rax, 1)
    inc %rcx
    jmp .right_star_loop
    
.riemann_copy_result:
    mov -300(%rbp), %rax
    mov $0, %rcx
.copy_result_loop:
    cmp $5, %rcx
    jge .riemann_done
    mov %rcx, %rbx
    imul $8, %rbx
    movsd -520(%rbp, %rbx, 1), %xmm0
    movsd %xmm0, (%rax, %rbx, 1)
    inc %rcx
    jmp .copy_result_loop
    
.riemann_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

.cons_impl:
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsi)
    
    movsd (%rdi), %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsi)
    
    movsd (%rdi), %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsi)
    
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    lea .LC20, %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd 56(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsi)
    
    ret

.phys_impl:
    movsd 8(%rdi), %xmm5
    
    movsd (%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdx)
    
    movsd 8(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd 40(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rdx)
    
    movsd 16(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 16(%rdx)
    
    movsd 24(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 24(%rdx)
    
    movsd 32(%rsi), %xmm0
    movsd 40(%rdi), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rdx)
    
    ret

.star_impl:
    movsd 8(%rdi), %xmm3
    
    subsd %xmm3, %xmm0
    
    movsd 8(%rdi), %xmm4
    subsd %xmm1, %xmm4
    
    movsd (%rdi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    
    movsd 16(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 16(%rdx)
    
    movsd 24(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 24(%rdx)
    
    movsd (%rdx), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rdx)
    
    movsd 32(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd 40(%rdi), %xmm6
    movsd 8(%rdi), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 32(%rdx)
    
    ret

.section .rodata
.LC0: .double 0.0
.LC1: .double 1e-99
.LC2: .double 0.85
.LC3: .double 0.10
.LC4: .double 1.0
.LC5: .double 0.75
.LC6: .double 0.50
.LC7: .double 2.0
.LC8: .double 7.0
.LC9: .double 11.0
.LC10: .double 6.0
.LC11: .double 5.0
.LC12: .double 4.0
.LC13: .double 3.0
.LC14: .double 1.083333333333
.LC15: .double 0.25
.LC16: .double 1e-36
.LC17: .double 0.1
.LC18: .double 0.6
.LC19: .double 0.3
.LC20: .double 0.5
