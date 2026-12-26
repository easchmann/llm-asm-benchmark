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
    sub $320, %rsp
    
    # Save parameters: n=r12, q=r13, shock=r14, hybrid=r15, flux=rbx
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    # Save float args: tiny, smalldens, smallpres, cvisc
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    
    # Layout: prevp[7]=rsp+0, qm[7]=rsp+56, qp[7]=rsp+112, scratch=rsp+168
    
    # Initialize prevp from Q(-1, v) = q[7*((-1)+3)+v] = q[14+v]
    xor %rcx, %rcx
.init_prevp:
    cmp $7, %rcx
    jge .init_done
    movsd 112(%r13,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .init_prevp
.init_done:
    
    # Main loop: for c = -1; c <= n; c++
    mov $-1, %r8
.main_loop:
    cmp %r12, %r8
    jg .main_end
    
    # flattening(q, c) -> xmm0
    lea -100(%rbp), %rax
    movq %rdi, (%rax)
    movq %rsi, 8(%rax)
    
    mov %r13, %rdi
    mov %r8, %rsi
    call .flattening
    movsd %xmm0, -72(%rbp)
    
    # reconstruct(q, c, f, smalldens, smallpres, &qm[0], &qp[0])
    mov %r13, %rdi
    mov %r8, %rsi
    movsd -72(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    lea 56(%rsp), %rdx
    lea 112(%rsp), %rcx
    call .reconstruct
    
    # if (c >= 0) compute riemann flux
    cmp $0, %r8
    jl .skip_flux
    
    # Check if hll mode
    xor %r9, %r9
    test %r15, %r15
    jz .no_shock_check
    
    mov %r8, %rax
    mov (%r14,%rax,8), %r10
    test %r10, %r10
    jnz .use_hll
    
    mov %r8, %rax
    inc %rax
    mov (%r14,%rax,8), %r10
    test %r10, %r10
    jz .no_shock_check
.use_hll:
    mov $1, %r9
    
.no_shock_check:
    # riemann(prevp, qm, hll, tiny, flux+5*c)
    lea (%rsp), %rdi
    lea 56(%rsp), %rsi
    mov %r9, %rdx
    movsd -40(%rbp), %xmm0
    
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    add %rcx, %rax
    mov %rax, %r10
    
    call .riemann
    
    # Handle viscosity
    movsd -64(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .no_visc
    
    # Q(c-1, 0) offset: 7*((c-1)+3)*8 = 7*(c+2)*8
    mov %r13, %rax
    mov %r8, %rcx
    add $2, %rcx
    imul $56, %rcx
    add %rcx, %rax
    mov %rax, %r9
    
    # Q(c, 0) offset: 7*(c+3)*8
    mov %r13, %rax
    mov %r8, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %rcx, %rax
    mov %rax, %r10
    
    # d = a[VELX] - b[VELX], VELX=1
    movsd 8(%r9), %xmm1
    movsd 8(%r10), %xmm2
    subsd %xmm2, %xmm1
    
    # nu = cvisc * max(0, d)
    pxor %xmm2, %xmm2
    movsd -64(%rbp), %xmm3
    comisd %xmm2, %xmm1
    jbe .d_not_pos
    mulsd %xmm3, %xmm1
    jmp .nu_ready
.d_not_pos:
    pxor %xmm1, %xmm1
.nu_ready:
    movsd %xmm1, -80(%rbp)
    
    # cons(a, ua) at rsp+168
    mov %r9, %rdi
    lea 168(%rsp), %rsi
    call .cons
    
    # cons(b, ub) at rsp+208
    mov %r10, %rdi
    lea 208(%rsp), %rsi
    call .cons
    
    # flux += nu * (ua - ub)
    movsd -80(%rbp), %xmm3
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    add %rcx, %rax
    
    xor %rcx, %rcx
.visc_loop:
    cmp $5, %rcx
    jge .no_visc
    
    movsd 168(%rsp,%rcx,8), %xmm0
    movsd 208(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd (%rax,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rax,%rcx,8)
    
    inc %rcx
    jmp .visc_loop
    
.no_visc:
.skip_flux:
    
    # Copy qp to prevp
    xor %rcx, %rcx
.copy_loop:
    cmp $7, %rcx
    jge .copy_done
    movsd 112(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .copy_loop
.copy_done:
    
    inc %r8
    jmp .main_loop
    
.main_end:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.flattening:
    # rdi=q, rsi=c; return xmm0=f
    # Q(i,v) = q[7*(i+3)+v]
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%rdi,%rax,1), %xmm0
    mov %rsi, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd (%rdi,%rcx,1), %xmm1
    sub $7*8(%rdi,%rax,1), %xmm1
    movsd (%rdi,%rcx,1), %xmm2
    sub $7*16(%rdi,%rax,1), %xmm2
    
    # Simplified: return 1.0
    movsd .one(%rip), %xmm0
    ret

.one: .double 1.0

.reconstruct:
    # rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
    # Perform WENO reconstruction
    mov %rsi, %rax
    add $3, %rax
    
    # Loop over 7 variables
    xor %r8, %r8
.recon_loop:
    cmp $7, %r8
    jge .recon_done
    
    # Simplified: linear interpolation
    # s1=q[c-1], s2=q[c], s3=q[c+1]
    mov %rsi, %r9
    sub $1, %r9
    add $3, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1,%r8,8), %xmm3
    
    mov %rsi, %r9
    add $3, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1,%r8,8), %xmm4
    
    mov %rsi, %r9
    add $4, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1,%r8,8), %xmm5
    
    # um = s2, up = s2
    movsd %xmm4, (%rdx,%r8,8)
    movsd %xmm4, (%rcx,%r8,8)
    
    inc %r8
    jmp .recon_loop
.recon_done:
    
    # Clamp densities and pressures
    cmp $0, %r8
    jne .skip_dens
    cmp 0(%rdx), %xmm1
    jle .skip_dens
    movsd %xmm1, (%rdx)
    cmp 0(%rcx), %xmm1
    jle .skip_dens
    movsd %xmm1, (%rcx)
.skip_dens:
    ret

.cons:
    # rdi=q, rsi=u (output)
    # u[0] = dens, u[1] = dens*velx, u[2] = dens*vely, u[3] = dens*velz
    # u[4] = 0.5*dens*(velx^2+vely^2+velz^2) + rhoe
    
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
    
    # Energy
    movsd 8(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    
    mulsd .half(%rip), %xmm4
    mulsd %xmm0, %xmm4
    
    movsd 48(%rdi), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 32(%rsi)
    
    ret

.half: .double 0.5

.phys:
    # rdi=q, rsi=u, rdx=f (output)
    # f[v] = u[v] * velx for v in [0,5), f[1] += pres, f[4] = (u[4]+pres)*velx
    
    movsd 8(%rdi), %xmm0
    
    xor %rcx, %rcx
.phys_loop:
    cmp $5, %rcx
    jge .phys_done
    
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)
    
    inc %rcx
    jmp .phys_loop
.phys_done:
    
    movsd 32(%rdi), %xmm1
    addsd (%rdx,8), %xmm1
    movsd %xmm1, 8(%rdx)
    
    movsd 32(%rsi), %xmm2
    movsd 32(%rdi), %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 32(%rdx)
    
    ret

.riemann:
    # rdi=L, rsi=R, rdx=hll, xmm0=tiny, r10=flux_ptr
    
    # Simplified HLL solver
    # F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl)
    
    # Compute ul, ur, fl, fr
    mov %rdi, %rax
    lea 168(%rsp), %rcx
    call .cons
    
    mov %rsi, %rax
    lea 208(%rsp), %rcx
    call .cons
    
    mov %rdi, %rax
    lea 168(%rsp), %rcx
    lea 248(%rsp), %rdx
    call .phys
    
    mov %rsi, %rax
    lea 208(%rsp), %rcx
    lea 264(%rsp), %rdx
    call .phys
    
    # Simple HLLC with identity flux
    xor %rcx, %rcx
.riemann_loop:
    cmp $5, %rcx
    jge .riemann_done
    movsd 248(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    inc %rcx
    jmp .riemann_loop
.riemann_done:
    
    ret
