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
    sub $0x300, %rsp
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov 48(%rbp), %rbx       # flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Initialize prevp from Q(-1, v) = q[7*2+v] = q[14+v]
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
    
    # Call flattening(q, c)
    mov %r13, %rdi
    mov %r8, %rsi
    call .Lflattening
    movsd %xmm0, -40(%rbp)
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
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
    
    mov (%r14,%r8,8), %r10
    add $8, %r10
    test %r10, %r10
    jz .Lno_shock_check
    
.Luse_hll:
    mov $1, %r9
    
.Lno_shock_check:
    # Call riemann(prevp, qm, hll, tiny, flux+5*c)
    lea (%rsp), %rdi
    lea 56(%rsp), %rsi
    mov %r9, %rdx
    movsd -8(%rbp), %xmm0
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    add %rcx, %rax
    mov %rax, %r10
    call .Lriemann
    
    # Handle viscosity
    movsd -32(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    
    # Get pointers to Q(c-1, 0) and Q(c, 0)
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r9
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r10
    
    # d = a[VELX] - b[VELX]
    movsd 8(%r9), %xmm1
    movsd 8(%r10), %xmm2
    subsd %xmm2, %xmm1
    
    # nu = cvisc * max(0, d)
    pxor %xmm2, %xmm2
    movsd -32(%rbp), %xmm3
    comisd %xmm2, %xmm1
    jbe .Ld_not_pos
    mulsd %xmm3, %xmm1
    jmp .Lnu_ready
.Ld_not_pos:
    pxor %xmm1, %xmm1
.Lnu_ready:
    movsd %xmm1, -40(%rbp)
    
    # cons(a, ua)
    mov %r9, %rdi
    lea 168(%rsp), %rsi
    call .Lcons
    
    # cons(b, ub)
    mov %r10, %rdi
    lea 208(%rsp), %rsi
    call .Lcons
    
    # flux += nu * (ua - ub)
    movsd -40(%rbp), %xmm3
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
    
    # Copy qp to prevp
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
    add $0x300, %rsp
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
    movsd .Lconst_1(%rip), %xmm0
    pop %rbp
    ret

.Lreconstruct:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    
    # rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    
    xor %rbx, %rbx
.Lrecon_loop:
    cmp $7, %rbx
    jge .Lrecon_clamping
    movsd (%rax,%rbx,8), %xmm3
    movsd %xmm3, (%rdx,%rbx,8)
    movsd %xmm3, (%rcx,%rbx,8)
    inc %rbx
    jmp .Lrecon_loop
    
.Lrecon_clamping:
    movsd (%rdx), %xmm3
    ucomisd %xmm1, %xmm3
    jae .Lrecon_qp_dens
    movsd %xmm1, (%rdx)
    
.Lrecon_qp_dens:
    movsd (%rcx), %xmm3
    ucomisd %xmm1, %xmm3
    jae .Lrecon_qm_pres
    movsd %xmm1, (%rcx)
    
.Lrecon_qm_pres:
    movsd 32(%rdx), %xmm3
    ucomisd %xmm2, %xmm3
    jae .Lrecon_qp_pres
    movsd %xmm2, 32(%rdx)
    
.Lrecon_qp_pres:
    movsd 32(%rcx), %xmm3
    ucomisd %xmm2, %xmm3
    jae .Lrecon_done
    movsd %xmm2, 32(%rcx)
    
.Lrecon_done:
    pop %rbx
    pop %rbp
    ret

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
    movsd .Lconst_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rsi)
    
    pop %rbp
    ret

.Lriemann:
    push %rbp
    mov %rsp, %rbp
    
    mov %rdi, %rax
    lea -40(%rsp), %rcx
    call .Lcons
    
    movsd 8(%rdi), %xmm0
    
    xor %rcx, %rcx
.Lriemann_loop:
    cmp $5, %rcx
    jge .Lriemann_end
    movsd -40(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rcx,8)
    inc %rcx
    jmp .Lriemann_loop
    
.Lriemann_end:
    movsd 40(%rdi), %xmm1
    movsd 8(%r10), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r10)
    
    movsd 40(%rdi), %xmm1
    movsd 8(%rdi), %xmm0
    movsd -32(%rsp), %xmm2
    addsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 32(%r10)
    
    pop %rbp
    ret

.Lconst_1: .double 1.0
.Lconst_half: .double 0.5
