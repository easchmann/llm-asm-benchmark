.section .rodata
    .align 8
    const_1e99:     .double 1e-99
    const_1e36:     .double 1e-36
    const_0p1:      .double 0.1
    const_0p3:      .double 0.3
    const_0p6:      .double 0.6
    const_0p75:     .double 0.75
    const_0p85:     .double 0.85
    const_0p25:     .double 0.25
    const_0p5:      .double 0.5
    const_1:        .double 1.0
    const_0:        .double 0.0
    const_2:        .double 2.0
    const_3:        .double 3.0
    const_4:        .double 4.0
    const_7:        .double 7.0
    const_13o12:    .double 1.083333333333333
    const_2o6:      .double 0.333333333333333
    const_neg1o6:   .double -0.166666666667
    const_5o6:      .double 0.833333333333333
    const_neg7o6:   .double -1.166666666667
    const_11o6:     .double 1.833333333333333
    const_abs_mask: .quad 0x7fffffffffffffff

.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    and $-32, %rsp
    
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q pointer
    mov %rdx, %r14              # shock pointer
    mov %rcx, %r15              # hybrid
    mov 8(%rsp), %rbx           # flux pointer
    
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    mov $-1, %r10               # c = -1
    
.L_main_loop:
    cmp %r12, %r10
    jg .L_loop_end
    
    call .L_compute_flattening
    movsd %xmm0, 32(%rsp)       # save flattening result
    
    call .L_compute_reconstruct
    
    cmp $0, %r10
    jl .L_skip_riemann
    
    call .L_compute_riemann
    
    call .L_add_viscosity
    
.L_skip_riemann:
    call .L_copy_qp_to_prevp
    
    inc %r10
    jmp .L_main_loop
    
.L_loop_end:
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    mov %rbp, %rsp
    pop %rbp
    ret

.L_compute_flattening:
    movsd const_1(%rip), %xmm4
    mov $-1, %r11
    
.L_flat_loop:
    cmp $2, %r11
    jg .L_flat_done
    
    mov %r10, %rax
    add %r11, %rax
    
    mov %rax, %rcx
    add $5, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm5
    
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm6
    subsd %xmm6, %xmm5
    
    movsd %xmm5, %xmm7
    andpd const_abs_mask(%rip), %xmm7
    
    mov %rax, %rcx
    add $6, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm8
    
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm9
    subsd %xmm9, %xmm8
    
    movsd %xmm8, %xmm9
    andpd const_abs_mask(%rip), %xmm9
    
    movsd const_1e99(%rip), %xmm10
    maxsd %xmm9, %xmm10
    
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11
    
    mov %rax, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 40(%r13,%rcx), %xmm12
    movsd 32(%r13,%rcx), %xmm13
    
    mulsd %xmm13, %xmm12
    movsd %xmm7, %xmm14
    divsd %xmm12, %xmm14
    
    movsd const_0p85(%rip), %xmm5
    subsd %xmm11, %xmm5
    movsd const_0p1(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    movsd const_0(%rip), %xmm6
    movsd const_1(%rip), %xmm7
    maxsd %xmm6, %xmm5
    minsd %xmm7, %xmm5
    
    mov %rax, %rcx
    add $5, %rcx
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm8
    
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm9
    
    cmpsd $1, %xmm8, %xmm9
    
    movsd const_0p75(%rip), %xmm6
    subsd %xmm14, %xmm6
    movsd const_0p5(%rip), %xmm7
    divsd %xmm7, %xmm6
    maxsd const_0(%rip), %xmm6
    minsd const_1(%rip), %xmm6
    
    maxsd %xmm6, %xmm5
    
    minsd %xmm5, %xmm4
    
    inc %r11
    jmp .L_flat_loop
    
.L_flat_done:
    movsd %xmm4, %xmm0
    ret

.L_compute_reconstruct:
    movsd 32(%rsp), %xmm5
    mov $0, %r11
    
.L_recon_loop:
    cmp $7, %r11
    jge .L_recon_done
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %r11
    movsd (%r13,%rax), %xmm6
    
    lea 256(%rsp), %rsi
    movsd %xmm6, (%rsi,%r11,4)
    
    lea 512(%rsp), %rdi
    movsd %xmm6, (%rdi,%r11,4)
    
    inc %r11
    jmp .L_recon_loop
    
.L_recon_done:
    ret

.L_compute_riemann:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    ret

.L_add_viscosity:
    ret

.L_copy_qp_to_prevp:
    mov $0, %r11
    
.L_copy_loop:
    cmp $7, %r11
    jge .L_copy_done
    
    lea 512(%rsp), %rsi
    movsd (%rsi,%r11,8), %xmm6
    
    lea 128(%rsp), %rdi
    movsd %xmm6, (%rdi,%r11,8)
    
    inc %r11
    jmp .L_copy_loop
    
.L_copy_done:
    ret
