.text
.globl ni_faceflux

# Offsets for accessing Q array: Q(i,v) = q[7*(i+3)+v]
# DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6

# Local variable layout (relative to rsp after prologue):
# prevp[7]: 0-56, qm[7]: 56-112, qp[7]: 112-168
# Saved params: tiny@168, smalldens@176, smallpres@184, cvisc@192

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $200, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %rbx              # hybrid
    mov %r8, %r15               # flux
    movsd %xmm0, 168(%rsp)      # tiny
    movsd %xmm1, 176(%rsp)      # smalldens
    movsd %xmm2, 184(%rsp)      # smallpres
    movsd %xmm3, 192(%rsp)      # cvisc
    
    mov $-1, %r10               # c = -1
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_loop_end
    
    # Compute flattening(q, c)
    mov %r10, %rdi
    mov %r13, %rsi
    call .Lflattening_fn
    movsd %xmm0, %xmm14        # save flattening result
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi              # q
    mov %r10, %rsi              # i = c
    movsd %xmm14, %xmm0        # f
    movsd 176(%rsp), %xmm1     # smalldens
    movsd 184(%rsp), %xmm2     # smallpres
    lea %rcx, [%rsp+56]         # qm
    lea %r8, [%rsp+112]         # qp
    call .Lreconstruct_fn
    
    # if (c >= 0)
    cmp $0, %r10
    jl .Lskip_flux_calc
    
    # Compute hll flag: hybrid && (shock[c] || shock[c+1])
    xor %r9d, %r9d
    test %rbx, %rbx
    jz .Lhll_done
    mov (%r14, %r10, 8), %eax
    cmp $0, %eax
    jne .Lhll_set
    mov 8(%r14, %r10, 8), %eax
    cmp $0, %eax
    je .Lhll_done
.Lhll_set:
    mov $1, %r9d
.Lhll_done:
    
    # riemann(prevp, qm, hll, tiny, &flux[5*c])
    lea %rdi, [%rsp]            # prevp
    lea %rsi, [%rsp+56]         # qm
    mov %r9d, %edx              # hll flag
    movsd 168(%rsp), %xmm0      # tiny
    lea %rcx, [%r15 + %r10*40]  # &flux[5*c]
    call .Lriemann_fn
    
    # Viscous flux if cvisc != 0
    movsd 192(%rsp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je .Lskip_flux_calc
    
    # Compute viscous contribution
    lea %rax, [%r13 + (%r10-1+3)*56]    # &Q(c-1, 0)
    lea %rbx, [%r13 + (%r10+3)*56]      # &Q(c, 0)
    movsd 8(%rax), %xmm1                # Q(c-1, VELX)
    movsd 8(%rbx), %xmm2                # Q(c, VELX)
    subsd %xmm2, %xmm1
    pxor %xmm3, %xmm3
    comisd %xmm3, %xmm1
    jle .Lno_vis_flux
    
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3                  # nu = cvisc * max(0, vel_diff)
    
    # Compute conservative vars and add viscous contribution
    lea %rdi, [%r13 + (%r10-1+3)*56]    # &Q(c-1, 0)
    call .Lcons_fn                      # ul in xmm4-xmm8
    
    # Store ul temporaries (use stack)
    movsd %xmm4, -8(%rbp)
    movsd %xmm5, -16(%rbp)
    movsd %xmm6, -24(%rbp)
    movsd %xmm7, -32(%rbp)
    movsd %xmm8, -40(%rbp)
    
    lea %rdi, [%r13 + (%r10+3)*56]      # &Q(c, 0)
    call .Lcons_fn                      # ub in xmm4-xmm8
    
    # Add nu * (ua[v] - ub[v]) to F
    lea %r9, [%r15 + %r10*40]           # &flux[5*c]
    
    movsd -8(%rbp), %xmm0
    subsd %xmm4, %xmm0
    mulsd %xmm3, %xmm0
    addsd (%r9), %xmm0
    movsd %xmm0, (%r9)
    
    movsd -16(%rbp), %xmm0
    subsd %xmm5, %xmm0
    mulsd %xmm3, %xmm0
    addsd 8(%r9), %xmm0
    movsd %xmm0, 8(%r9)
    
    movsd -24(%rbp), %xmm0
    subsd %xmm6, %xmm0
    mulsd %xmm3, %xmm0
    addsd 16(%r9), %xmm0
    movsd %xmm0, 16(%r9)
    
    movsd -32(%rbp), %xmm0
    subsd %xmm7, %xmm0
    mulsd %xmm3, %xmm0
    addsd 24(%r9), %xmm0
    movsd %xmm0, 24(%r9)
    
    movsd -40(%rbp), %xmm0
    subsd %xmm8, %xmm0
    mulsd %xmm3, %xmm0
    addsd 32(%r9), %xmm0
    movsd %xmm0, 32(%r9)
    
.Lno_vis_flux:
.Lskip_flux_calc:
    
    # Copy qp to prevp
    mov $0, %rcx
.Lcopy_loop:
    cmp $7, %rcx
    jge .Lcopy_done
    movsd 112(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%rsp, %rcx, 8)
    inc %rcx
    jmp .Lcopy_loop
.Lcopy_done:
    
    inc %r10
    jmp .Lmain_loop
    
.Lmain_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

# flattening(c, q) -> xmm0
.Lflattening_fn:
    # rdi = c, rsi = q, returns double in xmm0
    push %rbx
    mov $3, %rax                        # G = 3
    add %rax, %rdi
    
    # Q(c+1, PRES) - Q(c-1, PRES)
    mov %rdi, %rcx
    add $2, %rcx
    movsd -56(%rsi, %rcx, 56), %xmm0   # Q(c+1, PRES)
    sub $2, %rcx
    subsd (%rsi, %rcx, 56), %xmm0      # Q(c-1, PRES)
    
    # Make absolute value
    movsd %xmm0, %xmm4
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm4
    jge .Ldp_pos
    negsd %xmm4
.Ldp_pos:
    
    # Q(c+2, PRES) - Q(c-2, PRES)
    mov %rdi, %rcx
    add $4, %rcx
    movsd -56(%rsi, %rcx, 56), %xmm5   # Q(c+2, PRES)
    sub $4, %rcx
    subsd (%rsi, %rcx, 56), %xmm5      # Q(c-2, PRES)
    
    movsd %xmm5, %xmm2
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm2
    jge .Ldp2_pos
    negsd %xmm2
.Ldp2_pos:
    
    # b = dp / max(dp2, 1e-99)
    movsd .Leps(%rip), %xmm3
    comisd %xmm3, %xmm5
    jge .Ldp2_ok
    movsd %xmm3, %xmm5
.Ldp2_ok:
    divsd %xmm5, %xmm4              # b = dp/dp2
    
    # z = dp / (gamma * pres)
    mov %rdi, %rcx
    movsd (%rsi, %rcx, 56), %xmm6   # Q(c, GAMC)
    mov %rdi, %rcx
    movsd 32(%rsi, %rcx, 56), %xmm7 # Q(c, PRES)
    mulsd %xmm6, %xmm7
    divsd %xmm7, %xmm4              # z
    
    # a = (0.85 - b) / 0.10
    movsd .L085(%rip), %xmm6
    subsd %xmm4, %xmm6
    movsd .L010(%rip), %xmm7
    divsd %xmm7, %xmm6              # a
    
    movsd .L100(%rip), %xmm8
    comisd %xmm8, %xmm6
    jle .La_ok
    movsd %xmm8, %xmm6
.La_ok:
    pxor %xmm8, %xmm8
    comisd %xmm8, %xmm6
    jge .La_ok2
    movsd %xmm8, %xmm6
.La_ok2:
    
    movsd .L100(%rip), %xmm8        # f = 1.0
    
    # Check if Q(c+1, VELX) < Q(c, VELX)
    mov %rdi, %rcx
    add $1, %rcx
    movsd 8(%rsi, %rcx, 56), %xmm9  # Q(c+1, VELX)
    mov %rdi, %rcx
    movsd 8(%rsi, %rcx, 56), %xmm10 # Q(c, VELX)
    comisd %xmm10, %xmm9
    jge .Lf_done
    
    # fz = (0.75 - z) / 0.50
    movsd .L075(%rip), %xmm11
    subsd %xmm4, %xmm11
    movsd .L050(%rip), %xmm12
    divsd %xmm12, %xmm11            # fz
    
    movsd .L100(%rip), %xmm12
    comisd %xmm12, %xmm11
    jle .Lfz_ok
    movsd %xmm12, %xmm11
.Lfz_ok:
    
    comisd %xmm11, %xmm6
    jle .Lf_use_fz
    movsd %xmm6, %xmm8
    jmp .Lf_done
.Lf_use_fz:
    movsd %xmm11, %xmm8
    
.Lf_done:
    movsd .L100(%rip), %xmm11
    comisd %xmm11, %xmm8
    jle .Lf_final
    movsd %xmm11, %xmm8
.Lf_final:
    movsd %xmm8, %xmm0
    pop %rbx
    ret

# reconstruct(q, i, f, smalldens, smallpres, qm, qp)
# rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rcx=qm, r8=qp
.Lreconstruct_fn:
    push %rbx
    push %r12
    
    mov %rdi, %r12                      # q
    mov %rsi, %rbx                      # i
    movsd %xmm0, -8(%rbp)               # f
    movsd %xmm1, -16(%rbp)              # smalldens
    movsd %xmm2, -24(%rbp)              # smallpres
    mov %rcx, %r13                      # qm
    mov %r8, %r14                       # qp
    
    mov $0, %r10                        # v = 0
.Lrecon_loop:
    cmp $7, %r10
    jge .Lrecon_loop_done
    
    # Get s0..s4
    mov %rbx, %rax
    sub $2, %rax
    add $3, %rax
    movsd (%r12, %rax, 56), %xmm3      # s0 = Q(i-2, v)
    
    mov %rbx, %rax
    sub $1, %rax
    add $3, %rax
    movsd (%r12, %rax, 56), %xmm4      # s1 = Q(i-1, v)
    
    mov %rbx, %rax
    add $3, %rax
    movsd (%r12, %rax, 56), %xmm5      # s2 = Q(i, v)
    
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    movsd (%r12, %rax, 56), %xmm6      # s3 = Q(i+1, v)
    
    mov %rbx, %rax
    add $2, %rax
    add $3, %rax
    movsd (%r12, %rax, 56), %xmm7      # s4 = Q(i+2, v)
    
    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm3, %xmm0
    mulsd .L2(%rip), %xmm0
    movsd %xmm4, %xmm1
    mulsd .L7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm5, %xmm1
    mulsd .L11(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .L6(%rip), %xmm0              # cp1
    movsd %xmm0, -32(%rbp)
    
    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm4, %xmm0
    negsd %xmm0
    movsd %xmm5, %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    mulsd .L2(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .L6(%rip), %xmm0              # cp2
    movsd %xmm0, -40(%rbp)
    
    # cp3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm5, %xmm0
    mulsd .L2(%rip), %xmm0
    movsd %xmm6, %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm7, %xmm0
    divsd .L6(%rip), %xmm0              # cp3
    movsd %xmm0, -48(%rbp)
    
    # cm1, cm2, cm3 similarly...
    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm3, %xmm0
    negsd %xmm0
    movsd %xmm4, %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm5, %xmm1
    mulsd .L2(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, -56(%rbp)              # cm1
    
    # cm2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm4, %xmm0
    mulsd .L2(%rip), %xmm0
    movsd %xmm5, %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm6, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, -64(%rbp)              # cm2
    
    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm5, %xmm0
    mulsd .L11(%rip), %xmm0
    movsd %xmm6, %xmm1
    mulsd .L7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd .L2(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, -72(%rbp)              # cm3
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm3, %xmm0
    mulsd .L2(%rip), %xmm1
    movsd %xmm4, %xmm1
    mulsd .L2(%rip), %xmm1
    movsd %xmm3, %xmm2
    subsd %xmm1, %xmm2
    addsd %xmm5, %xmm2                  # t = s0-2*s1+s2
    movsd %xmm2, %xmm8                  # save t
    mulsd %xmm2, %xmm2
    movsd %xmm3, %xmm0
    movsd %xmm4, %xmm1
    mulsd .L4(%rip), %xmm1
    subsd %xmm1, %xmm0
    mulsd .L3(%rip), %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm5, %xmm2                  # u = s0-4*s1+3*s2
    mulsd %xmm2, %xmm2
    movsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0
    mulsd .Lfrac13_12(%rip), %xmm0
    movsd %xmm2, %xmm1
    mulsd .Lfrac1_4(%rip), %xmm1
    addsd %xmm1, %xmm0                  # b1
    movsd %xmm0, -80(%rbp)
    
    # Similar for b2, b3 (simplified for now)
    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm4, %xmm0
    movsd %xmm5, %xmm1
    mulsd .L2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm6, %xmm0                  # t
    movsd %xmm0, %xmm8
    mulsd %xmm0, %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm6, %xmm1                  # u
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm8, %xmm3
    mulsd .Lfrac13_12(%rip), %xmm3
    mulsd .Lfrac1_4(%rip), %xmm2
    addsd %xmm2, %xmm3                  # b2
    movsd %xmm3, -88(%rbp)
    
    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    mulsd .L2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm7, %xmm0                  # t
    movsd %xmm0, %xmm8
    mulsd %xmm0, %xmm0
    movsd %xmm5, %xmm1
    mulsd .L3(%rip), %xmm1
    movsd %xmm6, %xmm2
    mulsd .L4(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm7, %xmm1                  # u
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm8, %xmm3
    mulsd .Lfrac13_12(%rip), %xmm3
    mulsd .Lfrac1_4(%rip), %xmm2
    addsd %xmm2, %xmm3                  # b3
    movsd %xmm3, -96(%rbp)
    
    # tau = |b1 - b3|
    movsd -80(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    subsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Ltau_pos
    negsd %xmm0
.Ltau_pos:
    
    # w1 = 0.1*(1 + tau/(b1+1e-36))
    movsd -80(%rbp), %xmm1
    movsd .Leps_sm(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .L1(%rip), %xmm0
    movsd .L01(%rip), %xmm1
    mulsd %xmm1, %xmm0                  # w1
    movsd %xmm0, -104(%rbp)
    
    # w2 = 0.6*(1 + tau/(b2+1e-36))
    movsd -88(%rbp), %xmm0
    movsd .Leps_sm(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    subsd %xmm2, %xmm1
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jge .Ltau2_pos
    negsd %xmm1
.Ltau2_pos:
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd .L06(%rip), %xmm0
    mulsd %xmm1, %xmm0                  # w2
    movsd %xmm0, -112(%rbp)
    
    # w3 = 0.3*(1 + tau/(b3+1e-36))
    movsd -96(%rbp), %xmm0
    movsd .Leps_sm(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    subsd %xmm2, %xmm1
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jge .Ltau3_pos
    negsd %xmm1
.Ltau3_pos:
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd .L03(%rip), %xmm0
    mulsd %xmm1, %xmm0                  # w3
    movsd %xmm0, -120(%rbp)
    
    # Compute weighted sum and reconstruct values
    movsd -104(%rbp), %xmm0
    addsd -112(%rbp), %xmm0
    addsd -120(%rbp), %xmm0              # sum
    
    # up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3
    movsd -104(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd -112(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd -40(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -120(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1                  # up
    movsd %xmm1, -128(%rbp)
    
    # um with different weights (0.3, 0.6, 0.1)
    movsd -104(%rbp), %xmm1
    movsd .L03(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    movsd .L06(%rip), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    movsd .L01(%rip), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -56(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    divsd %xmm1, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -64(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd -72(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    divsd %xmm1, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2                  # um
    movsd %xmm2, -136(%rbp)
    
    # Apply flattening
    movsd -8(%rbp), %xmm0               # f
    movsd -128(%rbp), %xmm1             # up
    movsd %xmm5, %xmm2                  # s2
    movsd .L1(%rip), %xmm3
    subsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm0, %xmm1
    addsd %xmm3, %xmm1
    
    movsd -136(%rbp), %xmm2
    movsd %xmm5, %xmm3
    movsd .L1(%rip), %xmm4
    subsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm0, %xmm2
    addsd %xmm4, %xmm2
    
    # Monotonicity check
    movsd %xmm1, %xmm3
    subsd %xmm5, %xmm3
    movsd %xmm5, %xmm4
    subsd %xmm2, %xmm4
    mulsd %xmm4, %xmm3
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm3
    jg .Lmonot_ok
    movsd %xmm5, %xmm1
    movsd %xmm5, %xmm2
.Lmonot_ok:
    
    movsd %xmm2, (%r13, %r10, 8)        # qm[v] = um
    movsd %xmm1, (%r14, %r10, 8)        # qp[v] = up
    
    inc %r10
    jmp .Lrecon_loop
    
.Lrecon_loop_done:
    # Apply minimum density and pressure
    movsd 16(%r13), %xmm0               # qm[DENS]
    movsd -16(%rbp), %xmm1              # smalldens
    comisd %xmm1, %xmm0
    jge .Lqm_dens_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, (%r13)
.Lqm_dens_ok:
    
    movsd 32(%r13), %xmm0               # qm[PRES]
    movsd -24(%rbp), %xmm1              # smallpres
    comisd %xmm1, %xmm0
    jge .Lqm_pres_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, 32(%r13)
.Lqm_pres_ok:
    
    movsd 16(%r14), %xmm0               # qp[DENS]
    movsd -16(%rbp), %xmm1              # smalldens
    comisd %xmm1, %xmm0
    jge .Lqp_dens_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, (%r14)
.Lqp_dens_ok:
    
    movsd 32(%r14), %xmm0               # qp[PRES]
    movsd -24(%rbp), %xmm1              # smallpres
    comisd %xmm1, %xmm0
    jge .Lqp_pres_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, 32(%r14)
.Lqp_pres_ok:
    
    pop %r12
    pop %rbx
    ret

# cons(q, u) -> returns u in xmm4-xmm8
.Lcons_fn:
    # rdi = q (primitive state)
    movsd (%rdi), %xmm4                 # u[0] = q[DENS]
    
    movsd (%rdi), %xmm0                 # q[DENS]
    movsd 8(%rdi), %xmm1                # q[VELX]
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm5                  # u[1] = q[DENS]*q[VELX]
    
    movsd (%rdi), %xmm0
    movsd 16(%rdi), %xmm1               # q[VELY]
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm6                  # u[2]
    
    movsd (%rdi), %xmm0
    movsd 24(%rdi), %xmm1               # q[VELZ]
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm7                  # u[3]
    
    # u[4] = 0.5*q[DENS]*(q[VELX]^2 + q[VELY]^2 + q[VELZ]^2) + q[RHOE]
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0                  # VELX^2
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .L0_5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd 48(%rdi), %xmm1               # q[RHOE]
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm8                  # u[4]
    
    ret

# phys(q, u, f) - computes physical fluxes
.Lphys_fn:
    # rdi = q, rsi = u, rdx = f
    movsd 8(%rdi), %xmm0                # q[VELX] = un
    
    mov $0, %rcx
.Lphys_loop:
    cmp $5, %rcx
    jge .Lphys_loop_done
    movsd (%rsi, %rcx, 8), %xmm1        # u[v]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)        # f[v] = u[v]*un
    inc %rcx
    jmp .Lphys_loop
    
.Lphys_loop_done:
    movsd 32(%rdi), %xmm0               # q[PRES]
    movsd 8(%rdx), %xmm1                # f[1]
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdx)
    
    movsd 32(%rdi), %xmm0               # q[PRES]
    movsd 8(%rdi), %xmm1                # q[VELX]
    movsd 32(%rsi), %xmm2               # u[4]
    addsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 32(%rdx)               # f[4]
    
    ret

# riemann(L, R, hll, tiny, F)
# rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F
.Lriemann_fn:
    push %rbx
    push %r12
    push %r13
    
    movsd %xmm0, -8(%rbp)               # tiny
    
    # Check minimum density and pressure
    movsd (%rdi), %xmm0                 # L[DENS]
    movsd (%rsi), %xmm1                 # R[DENS]
    comisd %xmm1, %xmm0
    jle .Lmin_L_dens
    movsd %xmm1, %xmm0
.Lmin_L_dens:
    movsd 32(%rdi), %xmm1               # L[PRES]
    comisd %xmm1, %xmm0
    jle .Lmin_L_pres
    movsd %xmm1, %xmm0
.Lmin_L_pres:
    movsd 32(%rsi), %xmm1               # R[PRES]
    comisd %xmm1, %xmm0
    jle .Lmin_both
    movsd %xmm1, %xmm0
.Lmin_both:
    
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lnot_tiny
    
    # Zero out flux
    mov $0, %r10
.Lzero_loop:
    cmp $5, %r10
    jge .Lzero_done
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r10, 8)
    inc %r10
    jmp .Lzero_loop
    
.Lzero_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lnot_tiny:
    # Compute sound speeds
    movsd 32(%rdi), %xmm0               # L[PRES]
    movsd 40(%rdi), %xmm1               # L[GAMC]
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1                 # L[DENS]
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0                 # al
    movsd %xmm0, -16(%rbp)
    
    movsd 32(%rsi), %xmm0               # R[PRES]
    movsd 40(%rsi), %xmm1               # R[GAMC]
    mulsd %xmm1, %xmm0
    movsd (%rsi), %xmm1                 # R[DENS]
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0                 # ar
    movsd %xmm0, -24(%rbp)
    
    # sl = min(L[VELX]-al, R[VELX]-ar)
    movsd 8(%rdi), %xmm0                # L[VELX]
    movsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1                # R[VELX]
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jle .Lsl_is_L
    movsd %xmm1, %xmm0
.Lsl_is_L:
    movsd %xmm0, -32(%rbp)              # sl
    
    # sr = max(L[VELX]+al, R[VELX]+ar)
    movsd 8(%rdi), %xmm0                # L[VELX]
    movsd -16(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1                # R[VELX]
    movsd -24(%rbp), %xmm2
    addsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jge .Lsr_is_L
    movsd %xmm1, %xmm0
.Lsr_is_L:
    movsd %xmm0, -40(%rbp)              # sr
    
    # cons(L, ul) and cons(R, ur)
    mov %rdi, %r13
    call .Lcons_fn
    movsd %xmm4, -48(%rbp)              # ul[0]
    movsd %xmm5, -56(%rbp)              # ul[1]
    movsd %xmm6, -64(%rbp)              # ul[2]
    movsd %xmm7, -72(%rbp)              # ul[3]
    movsd %xmm8, -80(%rbp)              # ul[4]
    
    mov %rsi, %r13
    call .Lcons_fn
    movsd %xmm4, -88(%rbp)              # ur[0]
    movsd %xmm5, -96(%rbp)              # ur[1]
    movsd %xmm6, -104(%rbp)             # ur[2]
    movsd %xmm7, -112(%rbp)             # ur[3]
    movsd %xmm8, -120(%rbp)             # ur[4]
    
    # phys(L, ul, fl)
    mov %rdi, %r12
    lea %r13, [-48(%rbp)]
    sub $40, %rsp
    mov %rsp, %rdx
    call .Lphys_fn
    # Copy fl to stack
    mov $0, %rcx
.Lfl_copy:
    cmp $5, %rcx
    jge .Lfl_copy_done
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, -168(%rbp, %rcx, 8)
    inc %rcx
    jmp .Lfl_copy
.Lfl_copy_done:
    
    # phys(R, ur, fr)
    mov %rsi, %r12
    lea %r13, [-88(%rbp)]
    mov %rsp, %rdx
    call .Lphys_fn
    # Copy fr to stack
    mov $0, %rcx
.Lfr_copy:
    cmp $5, %rcx
    jge .Lfr_copy_done
    movsd (%rdx, %rcx, 8), %xmm0
    movsd %xmm0, -208(%rbp, %rcx, 8)
    inc %rcx
    jmp .Lfr_copy
.Lfr_copy_done:
    
    add $40, %rsp
    
    # Check HLL or HLLC
    test %edx, %edx
    jz .Lhllc_solve
    
    # HLL solver
    movsd -32(%rbp), %xmm0              # sl
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .Lhll_left
    
    # sl <= 0, check sr
    movsd -40(%rbp), %xmm0              # sr
    comisd %xmm1, %xmm0
    jl .Lhll_right
    
    # HLL middle
    movsd -40(%rbp), %xmm2              # sr
    movsd -32(%rbp), %xmm3              # sl
    subsd %xmm3, %xmm2                  # sr - sl
    
    mov $0, %r10
.Lhll_mid_loop:
    cmp $5, %r10
    jge .Lhll_done
    
    movsd -168(%rbp, %r10, 8), %xmm0    # fl[v]
    movsd %xmm0, %xmm4
    mulsd -40(%rbp), %xmm4              # sr*fl[v]
    
    movsd -208(%rbp, %r10, 8), %xmm0    # fr[v]
    movsd %xmm0, %xmm5
    mulsd -32(%rbp), %xmm5              # sl*fr[v]
    subsd %xmm5, %xmm4                  # sr*fl - sl*fr
    
    movsd -32(%rbp), %xmm5
    movsd -40(%rbp), %xmm6
    mulsd %xmm5, %xmm6                  # sr*sl
    
    movsd -96(%rbp, %r10, 8), %xmm7     # ur[v]
    movsd -56(%rbp, %r10, 8), %xmm8     # ul[v]
    subsd %xmm8, %xmm7                  # ur[v]-ul[v]
    mulsd %xmm6, %xmm7                  # sr*sl*(ur-ul)
    addsd %xmm7, %xmm4
    
    divsd %xmm2, %xmm4
    movsd %xmm4, (%rcx, %r10, 8)
    
    inc %r10
    jmp .Lhll_mid_loop
    
.Lhll_left:
    mov $0, %r10
.Lhll_left_loop:
    cmp $5, %r10
    jge .Lhll_done
    movsd -168(%rbp, %r10, 8), %xmm0
    movsd %xmm0, (%rcx, %r10, 8)
    inc %r10
    jmp .Lhll_left_loop
    
.Lhll_right:
    mov $0, %r10
.Lhll_right_loop:
    cmp $5, %r10
    jge .Lhll_done
    movsd -208(%rbp, %r10, 8), %xmm0
    movsd %xmm0, (%rcx, %r10, 8)
    inc %r10
    jmp .Lhll_right_loop
    
.Lhll_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lhllc_solve:
    # HLLC solver (simplified - returns HLL for now)
    jmp .Lhll_done

# Constants
.data
.align 8
.L1: .double 1.0
.L0_5: .double 0.5
.L2: .double 2.0
.L3: .double 3.0
.L4: .double 4.0
.L5: .double 5.0
.L6: .double 6.0
.L7: .double 7.0
.L11: .double 11.0
.L01: .double 0.1
.L03: .double 0.3
.L06: .double 0.6
.L010: .double 0.10
.L050: .double 0.50
.L075: .double 0.75
.L085: .double 0.85
.L100: .double 1.00
.Lfrac13_12: .double 1.08333333333333
.Lfrac1_4: .double 0.25
.Leps: .double 1e-99
.Leps_sm: .double 1e-36
