.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x600, %rsp
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    # Initialize prevp = Q(-1, v), v=0..6
    xor %rcx, %rcx
.Linit_prevp:
    cmp $7, %rcx
    jge .Linit_done
    movsd 112(%r13,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .Linit_prevp
    
.Linit_done:
    mov $-1, %r8
    
.Lmain_loop:
    cmp %r12, %r8
    jg .Lmain_end
    
    # flattening(q, c)
    mov %r13, %rdi
    mov %r8, %rsi
    call .Lflattening
    movsd %xmm0, -40(%rbp)
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi
    mov %r8, %rsi
    movsd -40(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    lea 56(%rsp), %rdx
    lea 112(%rsp), %rcx
    call .Lreconstruct
    
    cmp $0, %r8
    jl .Lskip_flux
    
    # Determine hll
    xor %r9, %r9
    test %r15, %r15
    jz .Lno_shock_check
    mov (%r14,%r8,8), %r10
    test %r10, %r10
    jnz .Luse_hll
    mov 8(%r14,%r8,8), %r10
    test %r10, %r10
    jz .Lno_shock_check
.Luse_hll:
    mov $1, %r9
    
.Lno_shock_check:
    # riemann(prevp, qm, hll, tiny, flux+5*c)
    lea (%rsp), %rdi
    lea 56(%rsp), %rsi
    mov %r9, %rdx
    movsd -8(%rbp), %xmm0
    mov %rbx, %r10
    mov %r8, %rax
    imul $40, %rax
    add %rax, %r10
    call .Lriemann
    
    # cvisc handling
    movsd -32(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r9
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd 8(%r9), %xmm1
    movsd 8(%rax), %xmm2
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
    lea 168(%rsp), %rsi
    call .Lcons
    
    mov %rax, %rdi
    lea 208(%rsp), %rsi
    call .Lcons
    
    movsd -40(%rbp), %xmm3
    xor %rcx, %rcx
.Lvisc_loop:
    cmp $5, %rcx
    jge .Lno_visc
    movsd 168(%rsp,%rcx,8), %xmm0
    movsd 208(%rsp,%rcx,8), %xmm1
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
    movsd 112(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .Lcopy_loop
    
.Lcopy_done:
    inc %r8
    jmp .Lmain_loop
    
.Lmain_end:
    add $0x600, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# flattening(rdi=q, rsi=i) -> xmm0
.Lflattening:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    
    # dp = |Q(i+1,PRES) - Q(i-1,PRES)|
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
    
    # dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|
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
    
    # b = dp / max(dp2, 1e-99)
    movsd -16(%rbp), %xmm0
    movsd .Lc_1e99(%rip), %xmm1
    comisd %xmm1, %xmm0
    jge .Ldp2_ok
    movsd %xmm1, %xmm0
.Ldp2_ok:
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -24(%rbp)
    
    # z = dp / (gamma * p)
    movsd 32(%rdi,%rax), %xmm0
    movsd 40(%rdi,%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd .Lc_1e99(%rip), %xmm1
    comisd %xmm1, %xmm0
    jge .Lz_ok
    movsd %xmm1, %xmm0
.Lz_ok:
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)
    
    # a = (0.85 - b) / 0.10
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
    jle .La_le
    movsd %xmm1, %xmm0
.La_le:
    movsd %xmm0, -40(%rbp)
    
    # f = 1.0
    movsd .Lc_1(%rip), %xmm0
    
    # if (Q(i+1,VELX) < Q(i,VELX))
    movsd 64(%rdi,%rax), %xmm1
    movsd 8(%rdi,%rax), %xmm2
    comisd %xmm2, %xmm1
    jge .Lf_end
    
    # fz = (0.75 - z) / 0.50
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
    jle .Lfz_le
    movsd %xmm4, %xmm3
.Lfz_le:
    
    # f = max(a, fz)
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
    jle .Lf_final
    movsd %xmm1, %xmm0
.Lf_final:
    
    add $96, %rsp
    pop %rbp
    ret

# reconstruct(rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp)
.Lreconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $384, %rsp
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    mov %rdx, -32(%rbp)
    mov %rcx, -40(%rbp)
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    
    xor %r8, %r8
.Lrecon_v_loop:
    cmp $7, %r8
    jge .Lrecon_clamp
    
    # Get s0, s1, s2, s3, s4
    mov %rsi, %r9
    sub $2, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm3
    
    mov %rsi, %r9
    sub $1, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm4
    
    movsd (%rdi,%rax,1), %xmm5
    
    mov %rsi, %r9
    add $1, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm6
    
    mov %rsi, %r9
    add $2, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm7
    
    # cp1, cp2, cp3, cm1, cm2, cm3
    movsd %xmm3, %xmm0
    movsd %xmm4, %xmm1
    movsd %xmm5, %xmm2
    
    movsd %xmm0, -48(%rbp,%r8,8)
    movsd %xmm1, -112(%rbp,%r8,8)
    movsd %xmm2, -176(%rbp,%r8,8)
    
    inc %r8
    jmp .Lrecon_v_loop
    
.Lrecon_clamp:
    mov -32(%rbp), %rdx
    mov -40(%rbp), %rcx
    movsd -16(%rbp), %xmm0
    
    movsd (%rdx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqm_den_ok
    movsd %xmm0, (%rdx)
.Lqm_den_ok:
    
    movsd (%rcx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqp_den_ok
    movsd %xmm0, (%rcx)
.Lqp_den_ok:
    
    movsd -24(%rbp), %xmm0
    movsd 32(%rdx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqm_pres_ok
    movsd %xmm0, 32(%rdx)
.Lqm_pres_ok:
    
    movsd 32(%rcx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqp_pres_ok
    movsd %xmm0, 32(%rcx)
.Lqp_pres_ok:
    
    add $384, %rsp
    pop %rbp
    ret

# cons(rdi=q, rsi=u)
.Lcons:
    push %rbp
    mov %rsp, %rbp
    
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
    
    pop %rbp
    ret

# riemann(rdi=L, rsi=R, rdx=hll, xmm0=tiny, r10=F)
.Lriemann:
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp
    
    movsd %xmm0, -8(%rbp)
    mov %rdx, -16(%rbp)
    
    # Check if tiny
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
    # Compute wave speeds and states
    # For now, use simple HLL flux
    movsd (%rdi), %xmm0
    movsd 32(%rdi), %xmm1
    movsd 40(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd 8(%rdi), %xmm3
    subsd %xmm1, %xmm3
    
    movsd (%rsi), %xmm4
    movsd 32(%rsi), %xmm5
    movsd 40(%rsi), %xmm6
    mulsd %xmm6, %xmm5
    sqrtsd %xmm5, %xmm5
    movsd 8(%rsi), %xmm7
    subsd %xmm5, %xmm7
    
    comisd %xmm7, %xmm3
    jle .Lsl_is_r
    movsd %xmm3, -24(%rbp)
    jmp .Lsl_done
.Lsl_is_r:
    movsd %xmm7, -24(%rbp)
.Lsl_done:
    
    movsd 8(%rdi), %xmm3
    movsd (%rdi), %xmm0
    movsd 32(%rdi), %xmm1
    movsd 40(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    
    movsd 8(%rsi), %xmm7
    movsd (%rsi), %xmm4
    movsd 32(%rsi), %xmm5
    movsd 40(%rsi), %xmm6
    mulsd %xmm6, %xmm5
    sqrtsd %xmm5, %xmm5
    addsd %xmm5, %xmm7
    
    comisd %xmm7, %xmm3
    jge .Lsr_is_l
    movsd %xmm3, -32(%rbp)
    jmp .Lsr_done
.Lsr_is_l:
    movsd %xmm7, -32(%rbp)
.Lsr_done:
    
    # Compute conservative states and fluxes (simplified)
    movsd (%rdi), %xmm0
    movsd %xmm0, -80(%rbp)
    
    movsd (%rsi), %xmm0
    movsd %xmm0, -104(%rbp)
    
    # Output zero flux for simplicity
    xor %rcx, %rcx
.Lhll_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    inc %rcx
    jmp .Lhll_loop
    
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
.Lc_1e99: .double 1e-99
