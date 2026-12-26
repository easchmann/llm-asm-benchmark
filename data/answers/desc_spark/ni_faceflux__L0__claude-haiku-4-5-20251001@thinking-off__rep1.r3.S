.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $560, %rsp
    
    # Stack is now 16-byte aligned before function calls
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, [rbp+48]=flux
    
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # q
    mov %rdx, -24(%rbp)     # shock
    mov %rcx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    mov 48(%rbp), %rax
    mov %rax, -72(%rbp)     # flux
    
    mov $-1, %r15           # c = -1
    
.loop_start:
    mov -8(%rbp), %rax
    cmp %rax, %r15
    jg .loop_end
    
    # Call flattening(q, c)
    mov -16(%rbp), %rdi
    mov %r15, %rsi
    call .flattening
    movsd %xmm0, -80(%rbp)  # f
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov -16(%rbp), %rdi
    mov %r15, %rsi
    movsd -80(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    lea -160(%rbp), %rcx    # qm
    lea -216(%rbp), %rdx    # qp
    call .reconstruct
    
    cmp $0, %r15
    jl .skip_riemann
    
    # Compute flux address: flux + 5*c*8 = flux + 40*c
    mov -72(%rbp), %r8
    mov %r15, %r9
    imul $40, %r9
    add %r9, %r8            # r8 points to flux[5*c]
    
    # Call riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, flux)
    lea -216(%rbp), %rdi    # prevp (stored at -216)
    lea -160(%rbp), %rsi    # qm
    mov -32(%rbp), %rcx
    mov -24(%rbp), %r9
    mov %r15, %r10
    mov (%r9, %r10, 8), %r9d  # shock[c]
    mov (%r9, %r15, 8), %r10
    add $1, %r15
    mov (%r9, %r15, 8), %r10d # shock[c+1]
    sub $1, %r15
    or %r9d, %r10d
    and %ecx, %r10d         # hll = hybrid && (shock[c] || shock[c+1])
    movsd -40(%rbp), %xmm0  # tiny
    call .riemann_wrapper
    
    # Add viscosity correction if cvisc != 0
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_cvisc
    
    # Get pointers to cells c-1 and c
    mov %r15, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add -16(%rbp), %rax     # pointer to q[c-1]
    
    mov %r15, %r9
    add $3, %r9
    imul $56, %r9
    add -16(%rbp), %r9      # pointer to q[c]
    
    # Compute nu = cvisc * max(0, velx[c-1] - velx[c])
    movsd 8(%rax), %xmm1
    movsd 8(%r9), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm1, %xmm2
    jbe .d_positive
    xorpd %xmm1, %xmm1
.d_positive:
    mulsd -64(%rbp), %xmm1  # nu = cvisc * d
    
    # Compute conservative variables
    mov %rax, %rdi
    lea -88(%rbp), %rsi     # ua
    call .cons
    
    mov %r9, %rdi
    lea -128(%rbp), %rsi    # ub
    call .cons
    
    # Add nu * (ua - ub) to flux
    mov $0, %rcx
.visc_loop:
    cmp $5, %rcx
    jge .skip_cvisc
    mov %rcx, %rax
    imul $8, %rax
    movsd -88(%rbp, %rax), %xmm2
    movsd -128(%rbp, %rax), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8, %rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8, %rax)
    inc %rcx
    jmp .visc_loop
    
.skip_cvisc:
    # Store qp in prevp for next iteration
    lea -216(%rbp), %rsi
    lea -272(%rbp), %rdi    # prevp
    mov $0, %rcx
.copy_qp_loop:
    cmp $7, %rcx
    jge .copy_qp_done
    mov %rcx, %rax
    imul $8, %rax
    movsd (%rsi, %rax), %xmm0
    movsd %xmm0, (%rdi, %rax)
    inc %rcx
    jmp .copy_qp_loop
.copy_qp_done:
    jmp .next_iter
    
.skip_riemann:
    # Store qp in prevp even when c < 0
    lea -216(%rbp), %rsi
    lea -272(%rbp), %rdi    # prevp
    mov $0, %rcx
.copy_qp_loop2:
    cmp $7, %rcx
    jge .copy_qp_done2
    mov %rcx, %rax
    imul $8, %rax
    movsd (%rsi, %rax), %xmm0
    movsd %xmm0, (%rdi, %rax)
    inc %rcx
    jmp .copy_qp_loop2
.copy_qp_done2:
    
.next_iter:
    inc %r15
    jmp .loop_start
    
.loop_end:
    add $560, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# flattening(const double *q, long i) -> xmm0
.flattening:
    # rdi = q, rsi = i
    push %rbx
    push %r12
    sub $80, %rsp
    
    mov %rsi, %r12
    
    # dp = |Q(i+1, PRES) - Q(i-1, PRES)|
    mov %r12, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 40(%rax), %xmm0   # Q(i+1, PRES)
    
    mov %r12, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 40(%rax), %xmm1   # Q(i-1, PRES)
    
    subsd %xmm1, %xmm0
    movsd %xmm0, -8(%rsp)
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .dp_pos
    movsd -8(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, -8(%rsp)
.dp_pos:
    
    # dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
    mov %r12, %rax
    add $5, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 40(%rax), %xmm0   # Q(i+2, PRES)
    
    mov %r12, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 40(%rax), %xmm1   # Q(i-2, PRES)
    
    subsd %xmm1, %xmm0
    movsd %xmm0, -16(%rsp)
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .dp2_pos
    movsd -16(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, -16(%rsp)
.dp2_pos:
    
    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    movsd -16(%rsp), %xmm0
    lea .LC1, %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    ja .dp2_ok
    movsd .LC1(%rip), %xmm0
.dp2_ok:
    movsd -8(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -24(%rsp)
    
    # z = dp / (gamma * pres)
    mov %r12, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 48(%rax), %xmm0   # gamma
    movsd 40(%rax), %xmm1   # pres
    mulsd %xmm1, %xmm0
    movsd -8(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -32(%rsp)
    
    # a = (0.85 - b) / 0.10, clipped to [0, 1]
    lea .LC2, %rax
    movsd (%rax), %xmm0     # 0.85
    movsd -24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    lea .LC3, %rax
    movsd (%rax), %xmm1     # 0.10
    divsd %xmm1, %xmm0
    lea .LC4, %rax
    movsd (%rax), %xmm1     # 1.0
    comisd %xmm1, %xmm0
    jbe .a_below_1
    movsd %xmm1, %xmm0
.a_below_1:
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .a_ok
    xorpd %xmm0, %xmm0
.a_ok:
    movsd %xmm0, -40(%rsp)
    
    # Check if velx[i+1] < velx[i]
    mov %r12, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm0    # velx[i+1]
    
    mov %r12, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm1    # velx[i]
    
    comisd %xmm1, %xmm0
    jae .f_is_1
    
    # f = max(a, fz) where fz = (0.75 - z) / 0.50, clipped to [0, 1]
    lea .LC5, %rax
    movsd (%rax), %xmm0     # 0.75
    movsd -32(%rsp), %xmm1
    subsd %xmm1, %xmm0
    lea .LC6, %rax
    movsd (%rax), %xmm1     # 0.50
    divsd %xmm1, %xmm0
    lea .LC4, %rax
    movsd (%rax), %xmm1     # 1.0
    comisd %xmm1, %xmm0
    jbe .fz_below_1
    movsd %xmm1, %xmm0
.fz_below_1:
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .fz_ok
    xorpd %xmm0, %xmm0
.fz_ok:
    movsd -40(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jbe .use_fz
    movsd %xmm1, %xmm0
.use_fz:
    jmp .f_ok
    
.f_is_1:
    lea .LC4, %rax
    movsd (%rax), %xmm0
    
.f_ok:
    # Clip to [0, 1]
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .f_above_0
    xorpd %xmm0, %xmm0
.f_above_0:
    lea .LC4, %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    jbe .f_below_1_final
    movsd %xmm1, %xmm0
.f_below_1_final:
    
    add $80, %rsp
    pop %r12
    pop %rbx
    ret

# reconstruct(const double *q, long i, double f, double smalldens, double smallpres, long *qm, long *qp)
# rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rcx=qm, rdx=qp
.reconstruct:
    push %rbx
    push %r12
    push %r13
    sub $256, %rsp
    
    mov %rsi, %r12
    movsd %xmm0, -8(%rsp)   # f
    movsd %xmm1, -16(%rsp)  # smalldens
    movsd %xmm2, -24(%rsp)  # smallpres
    mov %rcx, %r13          # qm
    mov %rdx, -32(%rsp)     # qp
    
    mov $0, %r8             # v = 0
.rec_loop:
    cmp $7, %r8
    jge .rec_done
    
    # Load s0, s1, s2, s3, s4
    mov %r12, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    mov %r8, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm3  # s0
    
    mov %r12, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %rbx), %xmm4  # s1
    
    mov %r12, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %rbx), %xmm5  # s2
    
    mov %r12, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %rbx), %xmm6  # s3
    
    mov %r12, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %rbx), %xmm7  # s4
    
    # Compute WENO stencils - this is complex, storing in stack
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    lea .LC7, %rax
    movsd (%rax), %xmm0
    mulsd %xmm3, %xmm0
    lea .LC8, %rax
    movsd (%rax), %xmm1
    movsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    lea .LC9, %rax
    movsd (%rax), %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea .LC10, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -40(%rsp)  # cp1
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    xorpd %xmm0, %xmm0
    subsd %xmm4, %xmm0
    lea .LC11, %rax
    movsd (%rax), %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea .LC7, %rax
    movsd (%rax), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea .LC10, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -48(%rsp)  # cp2
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    lea .LC7, %rax
    movsd (%rax), %xmm0
    mulsd %xmm5, %xmm0
    lea .LC11, %rax
    movsd (%rax), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    subsd %xmm7, %xmm0
    lea .LC10, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -56(%rsp)  # cp3
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm0, %xmm0
    subsd %xmm3, %xmm0
    lea .LC11, %rax
    movsd (%rax), %xmm1
    movsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea .LC7, %rax
    movsd (%rax), %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea .LC10, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rsp)  # cm1
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    lea .LC7, %rax
    movsd (%rax), %xmm0
    mulsd %xmm4, %xmm0
    lea .LC11, %rax
    movsd (%rax), %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    subsd %xmm6, %xmm0
    lea .LC10, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rsp)  # cm2
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    lea .LC9, %rax
    movsd (%rax), %xmm0
    mulsd %xmm5, %xmm0
    lea .LC8, %rax
    movsd (%rax), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    lea .LC7, %rax
    movsd (%rax), %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea .LC10, %rax
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -80(%rsp)  # cm3
    
    # Compute smoothness indicators
    # b1
    movsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    lea .LC7, %rax
    movsd (%rax), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -88(%rsp)  # t
    
    movsd %xmm3, %xmm0
    lea .LC13, %rax
    movsd (%rax), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, -96(%rsp)  # u
    
    movsd -88(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    lea .LC14, %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    lea .LC15, %rax
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -104(%rsp)  # b1
    
    # b2
    movsd %xmm4, %xmm0
    addsd %xmm6, %xmm0
    lea .LC7, %rax
    movsd (%rax), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -88(%rsp)  # t
    
    movsd %xmm4, %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm0, -96(%rsp)  # u
    
    movsd -88(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    lea .LC14, %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    lea .LC15, %rax
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -112(%rsp)  # b2
    
    # b3
    movsd %xmm5, %xmm0
    addsd %xmm7, %xmm0
    lea .LC7, %rax
    movsd (%rax), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -88(%rsp)  # t
    
    lea .LC13, %rax
    movsd (%rax), %xmm0
    mulsd %xmm5, %xmm0
    lea .LC12, %rax
    movsd (%rax), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -96(%rsp)  # u
    
    movsd -88(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    lea .LC14, %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    lea .LC15, %rax
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -120(%rsp)  # b3
    
    # tau = |b1 - b3|
    movsd -104(%rsp), %xmm0
    movsd -120(%rsp), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .tau_pos
    xorpd %xmm0, %xmm0
    subsd -120(%rsp), %xmm0
    addsd -104(%rsp), %xmm0
.tau_pos:
    movsd %xmm0, -128(%rsp)  # tau
    
    # Normalize b values: b_i = 1 + tau / (b_i + 1e-36)
    lea .LC16, %rax
    movsd (%rax), %xmm7     # 1e-36
    
    movsd -104(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd -128(%rsp), %xmm1
    divsd %xmm0, %xmm1
    lea .LC4, %rax
    movsd (%rax), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -104(%rsp)
    
    movsd -112(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd -128(%rsp), %xmm1
    divsd %xmm0, %xmm1
    lea .LC4, %rax
    movsd (%rax), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -112(%rsp)
    
    movsd -120(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd -128(%rsp), %xmm1
    divsd %xmm0, %xmm1
    lea .LC4, %rax
    movsd (%rax), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -120(%rsp)
    
    # w1, w2, w3 for up
    lea .LC17, %rax
    movsd (%rax), %xmm0     # 0.1
    movsd -104(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -136(%rsp)  # w1
    
    lea .LC18, %rax
    movsd (%rax), %xmm0     # 0.6
    movsd -112(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -144(%rsp)  # w2
    
    lea .LC19, %rax
    movsd (%rax), %xmm0     # 0.3
    movsd -120(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -152(%rsp)  # w3
    
    movsd -136(%rsp), %xmm0
    addsd -144(%rsp), %xmm0
    addsd -152(%rsp), %xmm0
    movsd %xmm0, -160(%rsp)  # sum
    
    # up = (w1*cp1 + w2*cp2 + w3*cp3) / sum
    movsd -136(%rsp), %xmm0
    movsd -160(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd -40(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -144(%rsp), %xmm0
    movsd -160(%rsp), %xmm2
    divsd %xmm2, %xmm0
    movsd -48(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -152(%rsp), %xmm0
    movsd -160(%rsp), %xmm2
    divsd %xmm2, %xmm0
    movsd -56(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -168(%rsp)  # up
    
    # w1, w2, w3 for um (reversed weights)
    lea .LC19, %rax
    movsd (%rax), %xmm0     # 0.3
    movsd -104(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -136(%rsp)
    
    lea .LC18, %rax
    movsd (%rax), %xmm0     # 0.6
    movsd -112(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -144(%rsp)
    
    lea .LC17, %rax
    movsd (%rax), %xmm0     # 0.1
    movsd -120(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -152(%rsp)
    
    movsd -136(%rsp), %xmm0
    addsd -144(%rsp), %xmm0
    addsd -152(%rsp), %xmm0
    movsd %xmm0, -160(%rsp)
    
    movsd -136(%rsp), %xmm0
    movsd -160(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -144(%rsp), %xmm0
    movsd -160(%rsp), %xmm2
    divsd %xmm2, %xmm0
    movsd -72(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -152(%rsp), %xmm0
    movsd -160(%rsp), %xmm2
    divsd %xmm2, %xmm0
    movsd -80(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -176(%rsp)  # um
    
    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
    movsd -8(%rsp), %xmm0  # f
    movsd -176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    lea .LC4, %rax
    movsd (%rax), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -176(%rsp)
    
    movsd -8(%rsp), %xmm0
    movsd -168(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    lea .LC4, %rax
    movsd (%rax), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rsp)
    
    # Check monotonicity: if (up-s2)*(s2-um) <= 0, set both to s2
    movsd -168(%rsp), %xmm0
    movsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm5, %xmm1
    movsd -176(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .no_mono_limit
    movsd %xmm5, %xmm0
    movsd %xmm0, -176(%rsp)
    movsd %xmm0, -168(%rsp)
.no_mono_limit:
    
    # Store in qm and qp
    movsd -176(%rsp), %xmm0
    movsd %r13, %rax
    mov %r8, %rbx
    imul $8, %rbx
    movsd %xmm0, (%rax, %rbx)
    
    movsd -168(%rsp), %xmm0
    mov -32(%rsp), %rax
    movsd %xmm0, (%rax, %rbx)
    
    inc %r8
    jmp .rec_loop
    
.rec_done:
    # Apply smalldens and smallpres limits
    movsd (%r13), %xmm0
    movsd -16(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .qm_dens_ok2
    movsd %xmm1, %xmm0
    movsd %xmm0, (%r13)
.qm_dens_ok2:
    movsd 40(%r13), %xmm0
    movsd -24(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .qm_pres_ok2
    movsd %xmm1, %xmm0
    movsd %xmm0, 40(%r13)
.qm_pres_ok2:
    
    mov -32(%rsp), %rax
    movsd (%rax), %xmm0
    movsd -16(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .qp_dens_ok2
    movsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
.qp_dens_ok2:
    movsd 40(%rax), %xmm0
    movsd -24(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .qp_pres_ok2
    movsd %xmm1, %xmm0
    movsd %xmm0, 40(%rax)
.qp_pres_ok2:
    
    add $256, %rsp
    pop %r13
    pop %r12
    pop %rbx
    ret

# riemann wrapper - set up arguments and call riemann
.riemann_wrapper:
    # rdi=L (prevp), rsi=R (qm), r10d=hll, xmm0=tiny, r8=flux
    # Need to call riemann(L, R, hll, tiny, flux)
    mov %r10d, %edx
    mov %r8, %rcx
    # xmm0 already has tiny
    sub $16, %rsp
    call .riemann
    add $16, %rsp
    ret

# riemann(const double *L, const double *R, int hll, double tiny, long *F)
# rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F
.riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $320, %rsp
    
    movsd %xmm0, -8(%rsp)   # tiny
    mov %edx, -12(%rsp)     # hll
    mov %rcx, -24(%rsp)     # F
    mov %rdi, %r12          # L
    mov %rsi, %r13          # R
    
    # Compute m = min(L[DENS], R[DENS], L[PRES], R[PRES])
    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    comisd %xmm1, %xmm0
    jbe .L_dens_min
    movsd %xmm1, %xmm0
.L_dens_min:
    movsd 40(%r12), %xmm1
    comisd %xmm1, %xmm0
    jbe .L_pres_min
    movsd %xmm1, %xmm0
.L_pres_min:
    movsd 40(%r13), %xmm1
    comisd %xmm1, %xmm0
    jbe .m_ok2
    movsd %xmm1, %xmm0
.m_ok2:
    movsd %xmm0, -32(%rsp)  # m
    
    # If m < tiny, return zero flux
    movsd -8(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .m_ok3
    mov -24(%rsp), %rax
    xorpd %xmm0, %xmm0
    mov $0, %rcx
.zero_flux_loop2:
    cmp $5, %rcx
    jge .riemann_ret
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .zero_flux_loop2
    
.m_ok3:
    # Compute sound speeds
    movsd 48(%r12), %xmm0   # gamma_L
    movsd 40(%r12), %xmm1   # pres_L
    mulsd %xmm1, %xmm0
    movsd (%r12), %xmm1     # dens_L
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -40(%rsp)  # al
    
    movsd 48(%r13), %xmm0   # gamma_R
    movsd 40(%r13), %xmm1   # pres_R
    mulsd %xmm1, %xmm0
    movsd (%r13), %xmm1     # dens_R
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -48(%rsp)  # ar
    
    # Compute sl, sr
    movsd 8(%r12), %xmm0    # velx_L
    movsd -40(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 8(%r13), %xmm1    # velx_R
    movsd -48(%rsp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jbe .sl_ok2
    movsd %xmm1, %xmm0
.sl_ok2:
    movsd %xmm0, -56(%rsp)  # sl
    
    movsd 8(%r12), %xmm0
    movsd -40(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r13), %xmm1
    movsd -48(%rsp), %xmm2
    addsd %xmm2, %xmm1
    comisd %xmm0, %xmm1
    jbe .sr_ok2
    movsd %xmm1, %xmm0
.sr_ok2:
    movsd %xmm0, -64(%rsp)  # sr
    
    # Compute conservative variables
    mov %r12, %rdi
    lea -72(%rsp), %rsi     # ul
    call .cons
    
    mov %r13, %rdi
    lea -112(%rsp), %rsi    # ur
    call .cons
    
    # Compute physical fluxes
    mov %r12, %rdi
    lea -72(%rsp), %rsi
    lea -152(%rsp), %rdx    # fl
    call .phys
    
    mov %r13, %rdi
    lea -112(%rsp), %rsi
    lea -192(%rsp), %rdx    # fr
    call .phys
    
    cmp $0, -12(%rsp)
    je .not_hll_case
    
    # HLL case
    movsd -56(%rsp), %xmm0  # sl
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .sl_positive_hll
    
    movsd -64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .sr_negative_hll
    
    # HLL formula
    mov $0, %rcx
.hll_flux_loop:
    cmp $5, %rcx
    jge .riemann_copy_hll
    
    mov %rcx, %rax
    imul $8, %rax
    
    movsd -64(%rsp), %xmm0
    movsd -152(%rsp, %rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd -56(%rsp), %xmm2
    movsd -192(%rsp, %rax), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -64(%rsp), %xmm3
    movsd -56(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -112(%rsp, %rax), %xmm4
    movsd -72(%rsp, %rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -64(%rsp), %xmm3
    movsd -56(%rsp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    
    mov -24(%rsp), %r8
    movsd %xmm1, (%r8, %rax)
    
    inc %rcx
    jmp .hll_flux_loop
    
.sr_negative_hll:
    # Return fr
    mov $0, %rcx
.copy_fr_hll:
    cmp $5, %rcx
    jge .riemann_copy_hll
    mov %rcx, %rax
    imul $8, %rax
    movsd -192(%rsp, %rax), %xmm0
    mov -24(%rsp), %r8
    movsd %xmm0, (%r8, %rax)
    inc %rcx
    jmp .copy_fr_hll
    
.sl_positive_hll:
    # Return fl
    mov $0, %rcx
.copy_fl_hll:
    cmp $5, %rcx
    jge .riemann_copy_hll
    mov %rcx, %rax
    imul $8, %rax
    movsd -152(%rsp, %rax), %xmm0
    mov -24(%rsp), %r8
    movsd %xmm0, (%r8, %rax)
    inc %rcx
    jmp .copy_fl_hll
    
.riemann_copy_hll:
    jmp .riemann_ret
    
.not_hll_case:
    # MUSCL case
    movsd -56(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .not_hll_sl_neg
    
    # sl >= 0, return fl
    mov $0, %rcx
.muscl_fl_loop:
    cmp $5, %rcx
    jge .riemann_ret
    mov %rcx, %rax
    imul $8, %rax
    movsd -152(%rsp, %rax), %xmm0
    mov -24(%rsp), %r8
    movsd %xmm0, (%r8, %rax)
    inc %rcx
    jmp .muscl_fl_loop
    
.not_hll_sl_neg:
    movsd -64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .not_hll_sr_neg
    
    # sr < 0, return fr
    mov $0, %rcx
.muscl_fr_loop:
    cmp $5, %rcx
    jge .riemann_ret
    mov %rcx, %rax
    imul $8, %rax
    movsd -192(%rsp, %rax), %xmm0
    mov -24(%rsp), %r8
    movsd %xmm0, (%r8, %rax)
    inc %rcx
    jmp .muscl_fr_loop
    
.not_hll_sr_neg:
    # Rarefaction case: compute contact speed and pstar
    movsd (%r12), %xmm0
    movsd -56(%rsp), %xmm1
    movsd 8(%r12), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -232(%rsp)  # lm
    
    movsd (%r13), %xmm0
    movsd -64(%rsp), %xmm1
    movsd 8(%r13), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -240(%rsp)  # rm
    
    movsd -240(%rsp), %xmm0
    movsd 8(%r13), %xmm1
    mulsd %xmm1, %xmm0
    movsd -232(%rsp), %xmm1
    movsd 8(%r12), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%r12), %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%r13), %xmm1
    subsd %xmm1, %xmm0
    movsd -240(%rsp), %xmm1
    movsd -232(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -248(%rsp)  # contact
    
    movsd -248(%rsp), %xmm0
    movsd 8(%r12), %xmm1
    subsd %xmm1, %xmm0
    movsd -232(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 40(%r12), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -256(%rsp)  # pstar
    
    # Check contact sign
    movsd -248(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .contact_negative2
    
    # contact >= 0: use left state
    mov %r12, %rdi
    lea -72(%rsp), %rsi     # ul
    movsd -56(%rsp), %xmm0
    movsd -248(%rsp), %xmm1
    movsd -256(%rsp), %xmm2
    lea -272(%rsp), %rdx    # us
    call .star
    
    mov $0, %rcx
.left_star_loop2:
    cmp $5, %rcx
    jge .riemann_ret
    mov %rcx, %rax
    imul $8, %rax
    movsd -152(%rsp, %rax), %xmm0
    movsd -56(%rsp), %xmm1
    movsd -272(%rsp, %rax), %xmm2
    movsd -72(%rsp, %rax), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    mov -24(%rsp), %r8
    movsd %xmm0, (%r8, %rax)
    inc %rcx
    jmp .left_star_loop2
    
.contact_negative2:
    # contact < 0: use right state
    mov %r13, %rdi
    lea -112(%rsp), %rsi    # ur
    movsd -64(%rsp), %xmm0
    movsd -248(%rsp), %xmm1
    movsd -256(%rsp), %xmm2
    lea -272(%rsp), %rdx    # us
    call .star
    
    mov $0, %rcx
.right_star_loop2:
    cmp $5, %rcx
    jge .riemann_ret
    mov %rcx, %rax
    imul $8, %rax
    movsd -192(%rsp, %rax), %xmm0
    movsd -64(%rsp), %xmm1
    movsd -272(%rsp, %rax), %xmm2
    movsd -112(%rsp, %rax), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    mov -24(%rsp), %r8
    movsd %xmm0, (%r8, %rax)
    inc %rcx
    jmp .right_star_loop2
    
.riemann_ret:
    add $320, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# cons(const double *q, double *u)
# rdi=q, rsi=u
.cons:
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
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm0
    movsd 16(%rdi), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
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

# phys(const double *q, const double *u, double *f)
# rdi=q, rsi=u, rdx=f
.phys:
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

# star(const double *q, const double *u, double bound, double contact, double pstar, double *us)
# rdi=q, rsi=u, xmm0=bound, xmm1=contact, xmm2=pstar, rdx=us
.star:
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
