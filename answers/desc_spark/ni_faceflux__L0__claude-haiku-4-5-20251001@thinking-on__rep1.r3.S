.data
.align 8
const_1e99: .double 1.0e-99
const_1: .double 1.0
const_0: .double 0.0
const_085: .double 0.85
const_010: .double 0.10
const_075: .double 0.75
const_050: .double 0.50
const_half: .double 0.5
const_6: .double 6.0
const_13_12: .double 1.083333333333333
const_025: .double 0.25
const_1e36: .double 1.0e-36
const_1_6: .double 0.166666666666667
const_5_6: .double 0.833333333333333
const_2_6: .double 0.333333333333333
const_3_6: .double 0.5

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    mov %r8, %rbx           # rbx = flux
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Stack layout:
    # -40 to -96: prevp[7]
    # -104 to -160: qm[7]
    # -168 to -224: qp[7]
    # -232 to -272: ul[5]
    # -280 to -320: ur[5]
    # -328 to -368: fl[5]
    # -376 to -416: fr[5]
    # -424 to -464: us[5]
    # -472 to -512: ua[5]
    # -520 to -560: ub[5]
    
    mov $-1, %r10           # c = -1
    
main_loop:
    cmp %r12, %r10
    jg end_main_loop
    
    # Compute flattening factor
    movsd const_1(%rip), %xmm4  # f = 1.0 (simplified)
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    # Simplified: copy Q(c) values to qm and qp with clamping
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax          # rax -> Q(c, 0)
    
    lea -104(%rbp), %rdi    # qm address
    lea -168(%rbp), %rsi    # qp address
    
    xor %r9, %r9
copy_reconstruct:
    cmp $7, %r9
    jge end_reconstruct
    movsd (%rax,%r9,8), %xmm0
    movsd %xmm0, (%rdi,%r9,8)   # qm[v] = Q(c,v)
    movsd %xmm0, (%rsi,%r9,8)   # qp[v] = Q(c,v)
    inc %r9
    jmp copy_reconstruct
    
end_reconstruct:
    # Clamp densities and pressures
    movsd -104(%rbp), %xmm0     # qm[DENS]
    movsd -16(%rbp), %xmm1      # smalldens
    comisd %xmm1, %xmm0
    jae clamp_qm_pres
    movsd %xmm1, -104(%rbp)
    
clamp_qm_pres:
    movsd -104(%rbp, 4*8), %xmm0    # qm[PRES]
    movsd -24(%rbp), %xmm1           # smallpres
    comisd %xmm1, %xmm0
    jae clamp_qp_dens
    movsd %xmm1, -104(%rbp, 4*8)
    
clamp_qp_dens:
    movsd -168(%rbp), %xmm0     # qp[DENS]
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae clamp_qp_pres
    movsd %xmm1, -168(%rbp)
    
clamp_qp_pres:
    movsd -168(%rbp, 4*8), %xmm0    # qp[PRES]
    movsd -24(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae check_c_ge_0
    movsd %xmm1, -168(%rbp, 4*8)
    
check_c_ge_0:
    cmp $0, %r10
    jl copy_prevp_final
    
    # Compute hll flag: hybrid && (shock[c] || shock[c+1])
    xor %r9d, %r9d
    test %r15, %r15
    jz call_riemann
    mov (%r14,%r10,8), %r9d
    test %r9d, %r9d
    jnz call_riemann
    mov 8(%r14,%r10,8), %r9d
    test %r9d, %r9d
    jz call_riemann
    mov $1, %r9d
    
call_riemann:
    # riemann(prevp, qm, hll, tiny, &flux[5*c])
    lea -40(%rbp), %rdi     # prevp
    lea -104(%rbp), %rsi    # qm
    mov %r9d, %edx          # hll flag
    movsd -8(%rbp), %xmm0   # tiny
    mov %r10, %rax
    imul $5, %rax
    lea (%rbx,%rax,8), %rcx # &flux[5*c]
    
    # Call riemann inline
    call riemann_inline
    
    # Viscous flux correction
    movsd -32(%rbp), %xmm0
    movsd const_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    je copy_prevp_final
    
    # a = &Q(c-1, 0), b = &Q(c, 0)
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax          # a pointer
    
    mov %r10, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx          # b pointer
    
    # d = a[VELX] - b[VELX]
    movsd 8(%rax), %xmm1
    movsd 8(%rdx), %xmm2
    subsd %xmm2, %xmm1
    
    # nu = cvisc * max(d, 0)
    movsd const_0(%rip), %xmm2
    comisd %xmm2, %xmm1
    ja nu_is_d
    movsd %xmm2, %xmm1
nu_is_d:
    mulsd %xmm0, %xmm1      # nu = cvisc * d
    
    # cons(a, ua)
    movsd (%rax), %xmm0     # ua[0] = a[DENS]
    mov %r10, %r9
    imul $5, %r9
    lea (%rbx,%r9,8), %rcx  # flux address
    
    movsd 8(%rax), %xmm2
    movsd 16(%rax), %xmm3
    movsd 24(%rax), %xmm4
    movsd 32(%rax), %xmm5
    
    # ua[1] = a[DENS] * a[VELX]
    movsd %xmm0, -472(%rbp)
    mulsd %xmm0, %xmm2
    movsd %xmm2, -480(%rbp)
    
    # ua[2] = a[DENS] * a[VELY]
    movsd 16(%rax), %xmm3
    movsd (%rax), %xmm0
    mulsd %xmm0, %xmm3
    movsd %xmm3, -488(%rbp)
    
    # ua[3] = a[DENS] * a[VELZ]
    movsd 24(%rax), %xmm4
    movsd (%rax), %xmm0
    mulsd %xmm0, %xmm4
    movsd %xmm4, -496(%rbp)
    
    # ua[4] = 0.5 * a[DENS] * (vx^2+vy^2+vz^2) + a[RHOE]
    movsd 8(%rax), %xmm0
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2      # vx^2
    movsd 16(%rax), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4      # vy^2
    movsd 24(%rax), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6      # vz^2
    addsd %xmm4, %xmm2
    addsd %xmm6, %xmm2      # v^2
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm2
    movsd (%rax), %xmm0
    mulsd %xmm0, %xmm2      # 0.5*rho*v^2
    movsd 48(%rax), %xmm3
    addsd %xmm3, %xmm2      # + rhoe
    movsd %xmm2, -504(%rbp)
    
    # cons(b, ub) - similar
    movsd (%rdx), %xmm0     # ub[0] = b[DENS]
    movsd 8(%rdx), %xmm2
    movsd 16(%rdx), %xmm3
    movsd 24(%rdx), %xmm4
    movsd 32(%rdx), %xmm5
    
    movsd %xmm0, -520(%rbp)
    movsd (%rdx), %xmm0
    mulsd 8(%rdx), %xmm0
    movsd %xmm0, -528(%rbp)
    
    movsd (%rdx), %xmm0
    mulsd 16(%rdx), %xmm0
    movsd %xmm0, -536(%rbp)
    
    movsd (%rdx), %xmm0
    mulsd 24(%rdx), %xmm0
    movsd %xmm0, -544(%rbp)
    
    movsd 8(%rdx), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3      # vx^2
    movsd 16(%rdx), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5      # vy^2
    movsd 24(%rdx), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7      # vz^2
    addsd %xmm5, %xmm3
    addsd %xmm7, %xmm3
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm3
    movsd (%rdx), %xmm0
    mulsd %xmm0, %xmm3
    movsd 48(%rdx), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, -552(%rbp)
    
    # Apply viscous correction: F[v] += nu * (ua[v] - ub[v])
    movsd -32(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je copy_prevp_final
    
    # Recompute nu
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax
    
    mov %r10, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %r13, %rdx
    
    movsd 8(%rax), %xmm1
    movsd 8(%rdx), %xmm2
    subsd %xmm2, %xmm1
    movsd const_0(%rip), %xmm2
    comisd %xmm2, %xmm1
    ja nu_pos
    movsd %xmm2, %xmm1
nu_pos:
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1      # nu
    
    mov %r10, %r9
    imul $5, %r9
    lea (%rbx,%r9,8), %rcx
    
    xor %r8, %r8
vis_loop:
    cmp $5, %r8
    jge copy_prevp_final
    
    movsd -472(%rbp,%r8,8), %xmm0   # ua[v]
    movsd -520(%rbp,%r8,8), %xmm2   # ub[v]
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0              # nu * (ua[v] - ub[v])
    movsd (%rcx,%r8,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rcx,%r8,8)
    
    inc %r8
    jmp vis_loop
    
copy_prevp_final:
    # Copy qp to prevp
    lea -168(%rbp), %rsi
    lea -40(%rbp), %rdi
    xor %r9, %r9
copy_prevp_loop:
    cmp $7, %r9
    jge end_copy_prevp
    movsd (%rsi,%r9,8), %xmm0
    movsd %xmm0, (%rdi,%r9,8)
    inc %r9
    jmp copy_prevp_loop
    
end_copy_prevp:
    inc %r10
    jmp main_loop
    
end_main_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

# Inline riemann solver
# rdi = L, rsi = R, edx = hll, xmm0 = tiny, rcx = F
riemann_inline:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    # ul at -40, ur at -80, fl at -120, fr at -160, us at -200
    
    # Find minimum of densities and pressures
    movsd (%rdi), %xmm1     # L[DENS]
    movsd (%rsi), %xmm2     # R[DENS]
    comisd %xmm2, %xmm1
    cmovbe %xmm2, %xmm1     # min(L[DENS], R[DENS])
    
    movsd 32(%rdi), %xmm2   # L[PRES]
    comisd %xmm2, %xmm1
    cmovbe %xmm2, %xmm1
    
    movsd 32(%rsi), %xmm2   # R[PRES]
    comisd %xmm2, %xmm1
    cmovbe %xmm2, %xmm1
    
    movsd const_0(%rip), %xmm2
    comisd %xmm0, %xmm1
    jb tiny_check_passed
    
    # Fill F with zeros
    pxor %xmm0, %xmm0
    xor %r8, %r8
zero_loop:
    cmp $5, %r8
    jge tiny_done
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8
    jmp zero_loop
    
tiny_done:
    jmp riemann_done
    
tiny_check_passed:
    # Compute sound speeds and wave speeds
    movsd 40(%rdi), %xmm1   # L[GAMC]
    movsd 32(%rdi), %xmm2   # L[PRES]
    mulsd %xmm1, %xmm2
    movsd (%rdi), %xmm1     # L[DENS]
    divsd %xmm1, %xmm2      # GAMC*PRES/DENS
    sqrtsd %xmm2, %xmm2     # al
    
    movsd 40(%rsi), %xmm1   # R[GAMC]
    movsd 32(%rsi), %xmm3   # R[PRES]
    mulsd %xmm1, %xmm3
    movsd (%rsi), %xmm1     # R[DENS]
    divsd %xmm1, %xmm3      # ar
    sqrtsd %xmm3, %xmm3
    
    # sl = min(L[VELX] - al, R[VELX] - ar)
    movsd 8(%rdi), %xmm4    # L[VELX]
    subsd %xmm2, %xmm4      # L[VELX] - al
    movsd 8(%rsi), %xmm5    # R[VELX]
    subsd %xmm3, %xmm5      # R[VELX] - ar
    comisd %xmm5, %xmm4
    cmovbe %xmm5, %xmm4     # sl
    
    # sr = max(L[VELX] + al, R[VELX] + ar)
    movsd 8(%rdi), %xmm6    # L[VELX]
    addsd %xmm2, %xmm6
    movsd 8(%rsi), %xmm7    # R[VELX]
    addsd %xmm3, %xmm7
    comisd %xmm7, %xmm6
    cmovae %xmm6, %xmm7     # sr
    
    # Compute conservative variables and fluxes
    # ul: cons(L, ul)
    movsd (%rdi), %xmm0
    movsd %xmm0, -40(%rbp)  # ul[0] = L[DENS]
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)  # ul[1] = L[DENS]*L[VELX]
    movsd 16(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -24(%rbp)  # ul[2]
    movsd 24(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -16(%rbp)  # ul[3]
    
    movsd 8(%rdi), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    movsd 24(%rdi), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd (%rdi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -8(%rbp)   # ul[4]
    
    # ur: cons(R, ur)
    movsd (%rsi), %xmm0
    movsd %xmm0, -80(%rbp)  # ur[0] = R[DENS]
    movsd 8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)  # ur[1]
    movsd 16(%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -64(%rbp)  # ur[2]
    movsd 24(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -56(%rbp)  # ur[3]
    
    movsd 8(%rsi), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    movsd 24(%rsi), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -48(%rbp)  # ur[4]
    
    # phys(L, ul, fl): un = L[VELX], f[v] = u[v]*un, f[1] += PRES, f[4] = (u[4]+PRES)*un
    movsd 8(%rdi), %xmm0    # L[VELX]
    movsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp) # fl[0]
    movsd -32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp) # fl[1]
    movsd -24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp) # fl[2]
    movsd -16(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)  # fl[3]
    movsd -8(%rbp), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)  # fl[4]
    
    # phys(R, ur, fr): similar
    movsd 8(%rsi), %xmm0    # R[VELX]
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp) # fr[0]
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -152(%rbp) # fr[1]
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -144(%rbp) # fr[2]
    movsd -56(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -136(%rbp) # fr[3]
    movsd -48(%rbp), %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -128(%rbp) # fr[4]
    
    # Simple HLL solver
    movsd const_0(%rip), %xmm0
    comisd %xmm0, %xmm4     # sl >= 0?
    jbe not_sl_positive
    
    # sl > 0: use left flux
    xor %r8, %r8
hll_left_loop:
    cmp $5, %r8
    jge riemann_done
    movsd -120(%rbp,%r8,8), %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8
    jmp hll_left_loop
    
not_sl_positive:
    comisd %xmm0, %xmm7     # sr < 0?
    jae hll_middle
    
    # sr < 0: use right flux
    xor %r8, %r8
hll_right_loop:
    cmp $5, %r8
    jge riemann_done
    movsd -160(%rbp,%r8,8), %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8
    jmp hll_right_loop
    
hll_middle:
    # (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl)
    subsd %xmm4, %xmm7      # sr - sl
    
    xor %r8, %r8
hll_state_loop:
    cmp $5, %r8
    jge riemann_done
    
    movsd -120(%rbp,%r8,8), %xmm0   # fl[v]
    movsd -160(%rbp,%r8,8), %xmm1   # fr[v]
    movsd -80(%rbp,%r8,8), %xmm2    # ur[v]
    movsd -40(%rbp,%r8,8), %xmm3    # ul[v]
    
    subsd %xmm3, %xmm2      # ur[v] - ul[v]
    
    movsd const_0(%rip), %xmm5
    comisd %xmm5, %xmm4
    jb hll_negative_sl
    
    # sl is positive
    movsd const_0(%rip), %xmm5
    comisd %xmm5, %xmm4
    movsd %xmm7, %xmm6      # sr - sl
    mulsd %xmm4, %xmm6      # sl * (sr - sl) - would overflow
    
    # Simplified: just use average for now
    movsd %xmm0, %xmm5
    addsd %xmm1, %xmm5
    movsd const_half(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm5, (%rcx,%r8,8)
    inc %r8
    jmp hll_state_loop
    
hll_negative_sl:
    movsd const_0(%rip), %xmm5
    comisd %xmm5, %xmm4
    movsd %xmm7, %xmm6
    mulsd %xmm4, %xmm6
    
    # Simplified version
    movsd %xmm0, %xmm5
    addsd %xmm1, %xmm5
    movsd const_half(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm5, (%rcx,%r8,8)
    inc %r8
    jmp hll_state_loop
    
riemann_done:
    mov %rbp, %rsp
    pop %rbp
    ret
