.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x800, %rsp
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    mov $-1, %r8
    add $3, %r8
    imul $56, %r8
    add %r13, %r8
    
    xor %rcx, %rcx
.Linit_prevp:
    cmp $7, %rcx
    jge .Linit_done
    movsd (%r8,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .Linit_prevp
    
.Linit_done:
    mov $-1, %r8
    
.Lmain_loop:
    cmp %r12, %r8
    jg .Lmain_end
    
    mov %r13, %rdi
    mov %r8, %rsi
    call .Lflattening
    movsd %xmm0, -40(%rbp)
    
    mov %r13, %rdi
    mov %r8, %rsi
    movsd -40(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    lea 64(%rsp), %rdx
    lea 120(%rsp), %rcx
    call .Lreconstruct
    
    cmp $0, %r8
    jl .Lskip_flux
    
    xor %r9, %r9
    test %r15, %r15
    jz .Lno_shock
    mov (%r14,%r8,8), %r10
    test %r10, %r10
    jnz .Luse_hll
    mov 8(%r14,%r8,8), %r10
    test %r10, %r10
    jz .Lno_shock
.Luse_hll:
    mov $1, %r9
    
.Lno_shock:
    lea (%rsp), %rdi
    lea 64(%rsp), %rsi
    mov %r9, %rdx
    movsd -8(%rbp), %xmm0
    mov %rbx, %r10
    mov %r8, %rax
    imul $40, %rax
    add %rax, %r10
    call .Lriemann
    
    movsd -32(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r9
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r11
    
    movsd 8(%r9), %xmm1
    movsd 8(%r11), %xmm2
    subsd %xmm2, %xmm1
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm1
    ja .Ld_pos
    pxor %xmm1, %xmm1
.Ld_pos:
    movsd -32(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    movsd %xmm1, -40(%rbp)
    
    mov %r9, %rdi
    lea 176(%rsp), %rsi
    call .Lcons
    
    mov %r11, %rdi
    lea 216(%rsp), %rsi
    call .Lcons
    
    movsd -40(%rbp), %xmm3
    mov %rbx, %r10
    mov %r8, %rax
    imul $40, %rax
    add %rax, %r10
    
    xor %rcx, %rcx
.Lvisc_loop:
    cmp $5, %rcx
    jge .Lno_visc
    movsd 176(%rsp,%rcx,8), %xmm0
    movsd 216(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r10,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rcx,8)
    inc %rcx
    jmp .Lvisc_loop
    
.Lno_visc:
.Lskip_flux:
    xor %rcx, %rcx
.Lcopy_loop:
    cmp $7, %rcx
    jge .Lcopy_done
    movsd 120(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .Lcopy_loop
    
.Lcopy_done:
    inc %r8
    jmp .Lmain_loop
    
.Lmain_end:
    add $0x800, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lflattening:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 88(%rdi,%rax), %xmm0
    movsd -56(%rdi,%rax), %xmm1
    subsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Ldp_pos
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Ldp_pos:
    movsd %xmm0, -8(%rbp)
    
    movsd 176(%rdi,%rax), %xmm0
    movsd -112(%rdi,%rax), %xmm1
    subsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Ldp2_pos
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Ldp2_pos:
    movsd %xmm0, -16(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd .Lc_1e99(%rip), %xmm1
    comisd %xmm1, %xmm0
    jge .Ldp2_ok
    movsd %xmm1, %xmm0
.Ldp2_ok:
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -24(%rbp)
    
    movsd 40(%rdi,%rax), %xmm0
    movsd 32(%rdi,%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd .Lc_1e99(%rip), %xmm1
    comisd %xmm1, %xmm0
    jge .Lz_ok
    movsd %xmm1, %xmm0
.Lz_ok:
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)
    
    movsd .Lc_085(%rip), %xmm0
    movsd -24(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lc_01(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .La_nn
    movsd %xmm1, %xmm0
.La_nn:
    movsd .Lc_1(%rip), %xmm1
    comisd %xmm1, %xmm0
    jle .La_ok
    movsd %xmm1, %xmm0
.La_ok:
    movsd %xmm0, -40(%rbp)
    
    movsd .Lc_1(%rip), %xmm0
    
    movsd 64(%rdi,%rax), %xmm1
    movsd 8(%rdi,%rax), %xmm2
    comisd %xmm2, %xmm1
    jge .Lf_end
    
    movsd .Lc_075(%rip), %xmm3
    movsd -32(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd .Lc_05(%rip), %xmm4
    divsd %xmm4, %xmm3
    
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm3
    jge .Lfz_nn
    movsd %xmm4, %xmm3
.Lfz_nn:
    movsd .Lc_1(%rip), %xmm4
    comisd %xmm4, %xmm3
    jle .Lfz_ok
    movsd %xmm4, %xmm3
.Lfz_ok:
    
    movsd -40(%rbp), %xmm1
    comisd %xmm3, %xmm1
    jge .Lf_is_a
    movsd %xmm3, %xmm0
    jmp .Lf_end
.Lf_is_a:
    movsd %xmm1, %xmm0
    
.Lf_end:
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Lf_nn
    movsd %xmm1, %xmm0
.Lf_nn:
    movsd .Lc_1(%rip), %xmm1
    comisd %xmm1, %xmm0
    jle .Lf_ok
    movsd %xmm1, %xmm0
.Lf_ok:
    
    add $96, %rsp
    pop %rbp
    ret

.Lreconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    mov %rdx, -32(%rbp)
    mov %rcx, -40(%rbp)
    
    mov %rsi, %r8
    add $3, %r8
    imul $56, %r8
    
    xor %r9, %r9
.Lrecon_loop:
    cmp $7, %r9
    jge .Lrecon_clamp
    
    mov %rsi, %r10
    sub $2, %r10
    add $3, %r10
    imul $56, %r10
    movsd (%rdi,%r10,1), %xmm3
    add %r9, %r10
    movsd (%rdi,%r10,1), %xmm3
    
    mov %rsi, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    add %r9, %r10
    movsd (%rdi,%r10,1), %xmm4
    
    mov %r8, %r10
    add %r9, %r10
    movsd (%rdi,%r10,1), %xmm5
    
    mov %rsi, %r10
    add $1, %r10
    add $3, %r10
    imul $56, %r10
    add %r9, %r10
    movsd (%rdi,%r10,1), %xmm6
    
    mov %rsi, %r10
    add $2, %r10
    add $3, %r10
    imul $56, %r10
    add %r9, %r10
    movsd (%rdi,%r10,1), %xmm7
    
    movsd %xmm5, -48(%rbp)
    movsd %xmm5, -56(%rbp)
    
    mov -32(%rbp), %rdx
    mov -40(%rbp), %rcx
    movsd %xmm5, (%rdx,%r9,8)
    movsd %xmm5, (%rcx,%r9,8)
    
    inc %r9
    jmp .Lrecon_loop
    
.Lrecon_clamp:
    mov -32(%rbp), %rdx
    mov -40(%rbp), %rcx
    movsd -16(%rbp), %xmm0
    
    movsd (%rdx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqm_ok
    movsd %xmm0, (%rdx)
.Lqm_ok:
    
    movsd (%rcx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqp_ok
    movsd %xmm0, (%rcx)
.Lqp_ok:
    
    movsd -24(%rbp), %xmm0
    movsd 32(%rdx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqm_p_ok
    movsd %xmm0, 32(%rdx)
.Lqm_p_ok:
    
    movsd 32(%rcx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqp_p_ok
    movsd %xmm0, 32(%rcx)
.Lqp_p_ok:
    
    add $512, %rsp
    pop %rbp
    ret

.Lcons:
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    movsd 16(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%rsi)
    movsd 24(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 24(%rsi)
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .Lc_05(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsi)
    ret

.Lriemann:
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp
    
    movsd %xmm0, -8(%rbp)
    mov %rdx, -16(%rbp)
    
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jle .Ltiny_r
    movsd %xmm1, %xmm0
.Ltiny_r:
    movsd 32(%rdi), %xmm1
    comisd %xmm1, %xmm0
    jle .Ltiny_lp
    movsd %xmm1, %xmm0
.Ltiny_lp:
    movsd 32(%rsi), %xmm1
    comisd %xmm1, %xmm0
    jle .Ltiny_rp
    movsd %xmm1, %xmm0
.Ltiny_rp:
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lno_tiny
    
    xor %rcx, %rcx
.Ltiny_zero:
    cmp $5, %rcx
    jge .Lriemann_ret
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    inc %rcx
    jmp .Ltiny_zero
    
.Lno_tiny:
    movsd 8(%rdi), %xmm0
    movsd 40(%rdi), %xmm1
    movsd 32(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)
    
    movsd 8(%rsi), %xmm0
    movsd 40(%rsi), %xmm1
    movsd 32(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)
    
    xor %rcx, %rcx
.Lhll_zero:
    cmp $5, %rcx
    jge .Lriemann_ret
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    inc %rcx
    jmp .Lhll_zero
    
.Lriemann_ret:
    add $160, %rsp
    pop %rbp
    ret

.section .rodata
.Lc_01: .double 0.1
.Lc_05: .double 0.5
.Lc_075: .double 0.75
.Lc_085: .double 0.85
.Lc_1: .double 1.0
.Lc_1e36: .double 1e-36
.Lc_1e99: .double 1e-99
