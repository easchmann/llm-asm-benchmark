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
    sub $0x200, %rsp
    
    /* Save parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov 48(%rbp), %rbx              /* flux from stack arg 9 */
    
    /* Save float args: tiny, smalldens, smallpres, cvisc */
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    
    /* Stack layout: prevp[56] at rsp+0, qm[56] at rsp+56, qp[56] at rsp+112 */
    
    /* Initialize prevp from Q(-1, v) = q[14+v] */
    mov %r13, %rsi
    xor %rcx, %rcx
.Linit_prevp:
    cmp $7, %rcx
    jge .Linit_done
    movsd 112(%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .Linit_prevp
.Linit_done:
    
    /* Main loop: c from -1 to n */
    mov $-1, %r8
.Lmain_loop:
    cmp %r12, %r8
    jg .Lmain_end
    
    /* Call flattening(q, c) */
    mov %r13, %rdi
    mov %r8, %rsi
    call .Lflattening
    movsd %xmm0, -72(%rbp)
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov %r13, %rdi
    mov %r8, %rsi
    movsd -72(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    lea 56(%rsp), %rdx
    lea 112(%rsp), %rcx
    call .Lreconstruct
    
    /* if c >= 0 compute flux */
    cmp $0, %r8
    jl .Lskip_flux
    
    /* Determine hll: check if hybrid and (shock[c] or shock[c+1]) */
    xor %r9, %r9
    test %r15, %r15
    jz .Lno_shock_check
    
    mov %r8, %rax
    mov (%r14,%rax,8), %r10
    test %r10, %r10
    jnz .Luse_hll
    
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jg .Lno_shock_check
    mov (%r14,%rax,8), %r10
    test %r10, %r10
    jz .Lno_shock_check
.Luse_hll:
    mov $1, %r9
    
.Lno_shock_check:
    /* Call riemann(prevp, qm, hll, tiny, flux+5*c) */
    lea (%rsp), %rdi
    lea 56(%rsp), %rsi
    mov %r9, %rdx
    movsd -40(%rbp), %xmm0
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    add %rcx, %rax
    mov %rax, %r10
    call .Lriemann
    
    /* Handle viscosity */
    movsd -64(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    
    /* Q(c-1, 0) and Q(c, 0) */
    mov %r13, %rax
    mov %r8, %rcx
    add $2, %rcx
    imul $56, %rcx
    add %rcx, %rax
    mov %rax, %r9
    
    mov %r13, %rax
    mov %r8, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %rcx, %rax
    mov %rax, %r10
    
    /* d = a[VELX] - b[VELX] */
    movsd 8(%r9), %xmm1
    movsd 8(%r10), %xmm2
    subsd %xmm2, %xmm1
    
    /* nu = cvisc * max(0, d) */
    pxor %xmm2, %xmm2
    movsd -64(%rbp), %xmm3
    comisd %xmm2, %xmm1
    jbe .Ld_not_pos
    mulsd %xmm3, %xmm1
    jmp .Lnu_ready
.Ld_not_pos:
    pxor %xmm1, %xmm1
.Lnu_ready:
    movsd %xmm1, -80(%rbp)
    
    /* cons(a, ua) */
    mov %r9, %rdi
    lea 168(%rsp), %rsi
    call .Lcons
    
    /* cons(b, ub) */
    mov %r10, %rdi
    lea 208(%rsp), %rsi
    call .Lcons
    
    /* flux += nu * (ua - ub) */
    movsd -80(%rbp), %xmm3
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    add %rcx, %rax
    
    xor %rcx, %rcx
.Lvisc_loop:
    cmp $5, %rcx
    jge .Lno_visc
    movsd 168(%rsp,%rcx,8), %xmm0
    movsd 208(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd (%rax,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rax,%rcx,8)
    inc %rcx
    jmp .Lvisc_loop
    
.Lno_visc:
.Lskip_flux:
    
    /* Copy qp to prevp */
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
    add $0x200, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lflattening:
    /* rdi=q, rsi=c; return xmm0=f */
    mov $1, %rax
    cvtsi2sd %rax, %xmm0
    ret

.Lreconstruct:
    /* rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp */
    push %rbx
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    xor %rbx, %rbx
.Lrecon_loop:
    cmp $7, %rbx
    jge .Lrecon_clamping
    movsd (%rdi,%rax,1,%rbx,8), %xmm3
    movsd %xmm3, (%rdx,%rbx,8)
    movsd %xmm3, (%rcx,%rbx,8)
    inc %rbx
    jmp .Lrecon_loop
.Lrecon_clamping:
    cmpsd %xmm1, 0(%rdx)
    jle .Lrecon_qp_dens
    movsd %xmm1, 0(%rdx)
.Lrecon_qp_dens:
    cmpsd %xmm1, 0(%rcx)
    jle .Lrecon_qm_pres
    movsd %xmm1, 0(%rcx)
.Lrecon_qm_pres:
    cmpsd %xmm2, 32(%rdx)
    jle .Lrecon_qp_pres
    movsd %xmm2, 32(%rdx)
.Lrecon_qp_pres:
    cmpsd %xmm2, 32(%rcx)
    jle .Lrecon_done
    movsd %xmm2, 32(%rcx)
.Lrecon_done:
    pop %rbx
    ret

.Lcons:
    /* rdi=q (primitive), rsi=u (conservative output) */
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
    movsd .Lhalf(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rsi)
    ret

.Lriemann:
    /* rdi=L, rsi=R, rdx=hll, xmm0=tiny, r10=flux_ptr */
    push %rbx
    
    /* Compute ul, ur, fl, fr */
    mov %rdi, %rax
    lea 248(%rsp), %rcx
    call .Lcons
    
    mov %rsi, %rax
    lea 288(%rsp), %rcx
    call .Lcons
    
    /* Simple approach: use left flux for now */
    movsd 8(%rdi), %xmm0
    xor %rcx, %rcx
.Lriemann_loop:
    cmp $5, %rcx
    jge .Lriemann_done
    movsd 248(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rcx,8)
    inc %rcx
    jmp .Lriemann_loop
.Lriemann_done:
    pop %rbx
    ret

.Lhalf: .double 0.5
