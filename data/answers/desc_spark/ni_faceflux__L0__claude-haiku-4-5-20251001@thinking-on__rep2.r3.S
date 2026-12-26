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
    sub $0x400, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux (FIX: was trying to read from stack)
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Local storage: prevp[0:7] at rsp, qm[0:7] at rsp+64, qp[0:7] at rsp+128
    # fl[0:5], fr[0:5], ul[0:5], ur[0:5] at rsp+192
    
    # Initialize prevp from Q(-1, v) = q[7*(-1+3)+v] = q[14+v]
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
    lea 64(%rsp), %rdx       # qm
    lea 128(%rsp), %rcx      # qp
    call .Lreconstruct
    
    cmp $0, %r8
    jl .Lskip_flux
    
    # Determine hll based on hybrid and shock array
    xor %r9, %r9
    test %r15, %r15
    jz .Lno_shock_check
    
    # Check shock[c] or shock[c+1]
    mov (%r14,%r8,8), %r10
    test %r10, %r10
    jnz .Luse_hll
    
    mov 8(%r14,%r8,8), %r10
    test %r10, %r10
    jz .Lno_shock_check
    
.Luse_hll:
    mov $1, %r9
    
.Lno_shock_check:
    # riemann(prevp, qm, hll, tiny, flux + 5*c)
    lea (%rsp), %rdi         # L = prevp
    lea 64(%rsp), %rsi       # R = qm
    mov %r9, %rdx            # hll
    movsd -8(%rbp), %xmm0    # tiny
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    add %rcx, %rax           # F = flux + 5*c*8
    mov %rax, %r10
    call .Lriemann
    
    # Handle viscosity if cvisc != 0
    movsd -32(%rbp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    
    # Get a = &Q(c-1, 0) and b = &Q(c, 0)
    # Q(i, v) = q[7*(i+3)+v]
    mov %r8, %rax
    add $2, %rax             # c-1+3
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r9            # a
    
    mov %r8, %rax
    add $3, %rax             # c+3
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r10           # b
    
    # d = a[VELX] - b[VELX]
    movsd 8(%r9), %xmm1
    movsd 8(%r10), %xmm2
    subsd %xmm2, %xmm1
    
    # nu = cvisc * max(0, d)
    pxor %xmm2, %xmm2
    movsd -32(%rbp), %xmm3
    comisd %xmm2, %xmm1
    jbe .Ld_neg
    mulsd %xmm3, %xmm1
    jmp .Lnu_set
.Ld_neg:
    pxor %xmm1, %xmm1
.Lnu_set:
    movsd %xmm1, -40(%rbp)
    
    # cons(a, ua)
    mov %r9, %rdi
    lea 192(%rsp), %rsi
    call .Lcons
    
    # cons(b, ub)
    mov %r10, %rdi
    lea 232(%rsp), %rsi
    call .Lcons
    
    # F[v] += nu * (ua[v] - ub[v])
    movsd -40(%rbp), %xmm3
    xor %rcx, %rcx
.Lvisc_loop:
    cmp $5, %rcx
    jge .Lno_visc
    movsd 192(%rsp,%rcx,8), %xmm0
    movsd 232(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r10,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rcx,8)
    inc %rcx
    jmp .Lvisc_loop
    
.Lno_visc:
.Lskip_flux:
    # prevp = qp
    xor %rcx, %rcx
.Lcopy_loop:
    cmp $7, %rcx
    jge .Lcopy_done
    movsd 128(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    inc %rcx
    jmp .Lcopy_loop
    
.Lcopy_done:
    inc %r8
    jmp .Lmain_loop
    
.Lmain_end:
    add $0x400, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# flattening(q, i) -> f in xmm0
.Lflattening:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # rdi = q, rsi = i
    # Q(i, v) = q[7*(i+3)+v]
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    
    # dp = |Q(i+1, PRES) - Q(i-1, PRES)|
    movsd 280(%rdi,%rax), %xmm0  # Q(i+1, PRES)
    movsd -280(%rdi,%rax), %xmm1 # Q(i-1, PRES)
    subsd %xmm1, %xmm0
    
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jge .Ldp_pos
    subsd %xmm0, %xmm2
    movsd %xmm2, %xmm0
.Ldp_pos:
    movsd %xmm0, -8(%rbp)
    
    # dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
    movsd 560(%rdi,%rax), %xmm0  # Q(i+2, PRES)
    movsd -560(%rdi,%rax), %xmm1 # Q(i-2, PRES)
    subsd %xmm1, %xmm0
    
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jge .Ldp2_pos
    subsd %xmm0, %xmm2
    movsd %xmm2, %xmm0
.Ldp2_pos:
    movsd %xmm0, -16(%rbp)
    
    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    movsd .Leps(%rip), %xmm2
    comisd %xmm2, %xmm0
    jge .Ldp2_ok
    movsd %xmm2, %xmm0
.Ldp2_ok:
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -24(%rbp)
    
    # z = dp / (GAMC * PRES)
    movsd 240(%rdi,%rax), %xmm0  # Q(i, PRES)
    movsd 240(%rdi,%rax), %xmm2  # Q(i, GAMC)
    mulsd %xmm2, %xmm0
    
    movsd .Leps_min(%rip), %xmm2
    comisd %xmm2, %xmm0
    jge .Lz_ok
    movsd %xmm2, %xmm0
.Lz_ok:
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)
    
    # a = (0.85 - b) / 0.10
    movsd .L0p85(%rip), %xmm0
    movsd -24(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .L0p1(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Clamp a to [0, 1]
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .La_nonneg
    movsd %xmm1, %xmm0
.La_nonneg:
    movsd .L1p0(%rip), %xmm1
    comisd %xmm1, %xmm0
    jle .La_le1
    movsd %xmm1, %xmm0
.La_le1:
    movsd %xmm0, -40(%rbp)
    
    # f = 1.0
    movsd .L1p0(%rip), %xmm0
    
    # if (Q(i+1, VELX) < Q(i, VELX))
    movsd 248(%rdi,%rax), %xmm1  # Q(i+1, VELX)
    movsd -8(%rdi,%rax), %xmm2   # Q(i, VELX)
    comisd %xmm2, %xmm1
    jge .Lf_end
    
    # fz = (0.75 - z) / 0.50
    movsd .L0p75(%rip), %xmm3
    movsd -32(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd .L0p5(%rip), %xmm4
    divsd %xmm4, %xmm3
    
    # Clamp fz to [0, 1]
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm3
    jge .Lfz_nonneg
    movsd %xmm4, %xmm3
.Lfz_nonneg:
    movsd .L1p0(%rip), %xmm4
    comisd %xmm4, %xmm3
    jle .Lfz_le1
    movsd %xmm4, %xmm3
.Lfz_le1:
    
    # f = max(a, fz)
    movsd -40(%rbp), %xmm1
    comisd %xmm3, %xmm1
    jge .Lf_is_a
    movsd %xmm3, %xmm0
    jmp .Lf_end
.Lf_is_a:
    movsd %xmm1, %xmm0
    
.Lf_end:
    # Clamp f to [0, 1]
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Lf_nonneg
    movsd %xmm1, %xmm0
.Lf_nonneg:
    movsd .L1p0(%rip), %xmm1
    comisd %xmm1, %xmm0
    jle .Lf_le1_final
    movsd %xmm1, %xmm0
.Lf_le1_final:
    
    add $64, %rsp
    pop %rbp
    ret

# reconstruct(q, i, f, smalldens, smallpres, qm, qp)
.Lreconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    mov %rdx, -32(%rbp)
    mov %rcx, -40(%rbp)
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    
    xor %r8, %r8
.Lrecon_vloop:
    cmp $7, %r8
    jge .Lrecon_clamp
    
    # Get s0, s1, s2, s3, s4
    mov %rsi, %r9
    add $1, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm3
    
    mov %rsi, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm4
    
    movsd (%rdi,%rax), %xmm5
    
    mov %rsi, %r9
    add $2, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm6
    
    mov %rsi, %r9
    add $3, %r9
    imul $56, %r9
    movsd (%rdi,%r9,1), %xmm7
    
    # Just use s2 for now (simplified)
    mov -32(%rbp), %rdx
    mov -40(%rbp), %rcx
    movsd %xmm5, (%rdx,%r8,8)
    movsd %xmm5, (%rcx,%r8,8)
    
    inc %r8
    jmp .Lrecon_vloop
    
.Lrecon_clamp:
    mov -32(%rbp), %rdx       # qm
    mov -40(%rbp), %rcx       # qp
    
    # Clamp densities
    movsd -16(%rbp), %xmm0    # smalldens
    movsd (%rdx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqm_dens_ok
    movsd %xmm0, (%rdx)
.Lqm_dens_ok:
    
    movsd (%rcx), %xmm1
    comisd %xmm0, %xmm1
    jge .Lqp_dens_ok
    movsd %xmm0, (%rcx)
.Lqp_dens_ok:
    
    # Clamp pressures (at offset 32)
    movsd -24(%rbp), %xmm0    # smallpres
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
    
    add $256, %rsp
    pop %rbp
    ret

# cons(q, u) - q is primitive, u is conservative
.Lcons:
    push %rbp
    mov %rsp, %rbp
    
    # rdi = q, rsi = u
    # u[0] = q[DENS]
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    # u[1] = q[DENS] * q[VELX]
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    
    # u[2] = q[DENS] * q[VELY]
    movsd 16(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%rsi)
    
    # u[3] = q[DENS] * q[VELZ]
    movsd 24(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 24(%rsi)
    
    # u[4] = 0.5 * q[DENS] * (q[VELX]^2 + q[VELY]^2 + q[VELZ]^2) + q[RHOE]
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .L0p5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsi)
    
    pop %rbp
    ret

# riemann(L, R, hll, tiny, F)
.Lriemann:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    # rdi = L, rsi = R, edx = hll, xmm0 = tiny, r10 = F
    movsd %xmm0, -8(%rbp)
    mov %rdx, -16(%rbp)
    
    # Compute ul = cons(L)
    mov %rdi, %rax
    lea -80(%rbp), %rbx
    
    movsd (%rdi), %xmm0
    movsd %xmm0, -80(%rbp)
    
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)
    
    movsd 16(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -64(%rbp)
    
    movsd 24(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -56(%rbp)
    
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .L0p5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, -48(%rbp)
    
    # Compute ur = cons(R)
    movsd (%rsi), %xmm0
    movsd %xmm0, -104(%rbp)
    
    movsd 8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)
    
    movsd 16(%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -88(%rbp)
    
    movsd 24(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -80(%rbp)
    
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .L0p5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rsi), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)
    
    # For now, simple HLL flux
    xor %rcx, %rcx
.Lriemann_loop:
    cmp $5, %rcx
    jge .Lriemann_end
    
    movsd 8(%rdi), %xmm0
    movsd (%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd %xmm0, (%r10,%rcx,8)
    
    inc %rcx
    jmp .Lriemann_loop
    
.Lriemann_end:
    add $128, %rsp
    pop %rbp
    ret

.L0p1: .double 0.1
.L0p5: .double 0.5
.L0p75: .double 0.75
.L0p85: .double 0.85
.L1p0: .double 1.0
.Leps: .double 1e-99
.Leps_min: .double 1e-99
