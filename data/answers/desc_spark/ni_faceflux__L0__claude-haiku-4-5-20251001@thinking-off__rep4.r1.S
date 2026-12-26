.globl ni_faceflux
.text

ni_faceflux:
    /* Arguments (System V x86-64 ABI):
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    /* Save parameters on stack */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = q */
    mov %rdx, %r14        /* r14 = shock */
    mov %rcx, %r15        /* r15 = hybrid */
    mov %r8, %rbx         /* rbx = flux */
    
    movsd %xmm0, -8(%rbp)   /* tiny */
    movsd %xmm1, -16(%rbp)  /* smalldens */
    movsd %xmm2, -24(%rbp)  /* smallpres */
    movsd %xmm3, -32(%rbp)  /* cvisc */
    
    /* Stack layout for local arrays:
       -40 to -96:    qm (7 doubles)
       -104 to -160:  qp (7 doubles)
       -168 to -224:  prevp (7 doubles)
       -232 to -272:  ul (5 doubles)
       -280 to -320:  ur (5 doubles)
       -328 to -368:  fl (5 doubles)
       -376 to -416:  fr (5 doubles)
       -424 to -464:  us (5 doubles)
    */
    
    /* Main loop: for (long c = -1; c <= n; c++) */
    mov $-1, %rax         /* c = -1 */
    
.loop_main:
    cmp %r12, %rax         /* if c > n, exit loop */
    jg .done_loop
    
    /* Call flattening(q, c) - result in xmm0 */
    mov %r13, %rdi        /* q */
    mov %rax, %rsi        /* c */
    call .flattening_internal
    movsd %xmm0, -472(%rbp)  /* store flattening result temporarily */
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov %r13, %rdi        /* q */
    mov %rax, %rsi        /* c */
    movsd -472(%rbp), %xmm2  /* f */
    movsd -16(%rbp), %xmm3   /* smalldens */
    movsd -24(%rbp), %xmm4   /* smallpres */
    lea -96(%rbp), %rcx      /* qm */
    lea -160(%rbp), %r8      /* qp */
    call .reconstruct_internal
    
    /* Save c in r10 for later */
    mov %rax, %r10
    
    /* if (c >= 0) */
    cmp $0, %r10
    jl .skip_flux_calc
    
    /* F = flux + 5 * c */
    mov %r10, %r9
    imul $40, %r9           /* 5 * c * 8 */
    add %rbx, %r9           /* F pointer */
    
    /* Calculate hll parameter: hybrid && (shock[c] || shock[c+1]) */
    xor %edx, %edx
    cmp $0, %r15
    je .hll_calc_done
    
    /* Check shock[c] and shock[c+1] */
    movzx (%r14,%r10,8), %eax  /* shock[c] */
    or (%r14,%r10,8), %rax
    shr %rax
    add $1, %r10
    movzx (%r14,%r10,8), %edx
    or %edx, %eax
    and $1, %eax
    mov %eax, %edx
    mov %r10, %rax
    sub $1, %rax
    
.hll_calc_done:
    /* Call riemann(prevp, qm, hll, tiny, F) */
    lea -224(%rbp), %rdi    /* prevp */
    lea -96(%rbp), %rsi     /* qm */
    movsd -8(%rbp), %xmm0   /* tiny */
    mov %r9, %rcx           /* F */
    call .riemann_internal
    
    /* Artificial viscosity */
    movsd -32(%rbp), %xmm0  /* cvisc */
    movsd .zero_const(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_visc
    
    /* Get cell c-1 and c indices */
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax           /* (c-1+3)*7*8 */
    add %r13, %rax           /* a = &Q(c-1, 0) */
    
    mov %r10, %rcx
    add $3, %rcx
    imul $56, %rcx           /* (c+3)*7*8 */
    add %r13, %rcx           /* b = &Q(c, 0) */
    
    /* d = a[VELX] - b[VELX] */
    movsd 8(%rax), %xmm1     /* a[VELX] */
    movsd 8(%rcx), %xmm2     /* b[VELX] */
    subsd %xmm2, %xmm1
    
    /* nu = cvisc * (d > 0.0 ? d : 0.0) */
    movsd .zero_const(%rip), %xmm2
    maxsd %xmm2, %xmm1
    mulsd -32(%rbp), %xmm1   /* nu = cvisc * max(d, 0) */
    
    /* Compute conservative vars for viscous flux */
    mov %rax, %rdi
    lea -272(%rbp), %rsi     /* ua */
    call .cons_internal
    
    mov %rcx, %rdi
    lea -320(%rbp), %rsi     /* ub */
    call .cons_internal
    
    /* Add viscous contribution: F[v] += nu * (ua[v] - ub[v]) for v in 0..4 */
    movsd %xmm1, -480(%rbp)  /* save nu */
    
    xor %eax, %eax
.visc_loop:
    cmp $5, %eax
    jge .skip_visc
    
    movsd -272(%rbp,%rax,8), %xmm0   /* ua[v] */
    subsd -320(%rbp,%rax,8), %xmm0   /* ua[v] - ub[v] */
    mulsd -480(%rbp), %xmm0          /* nu * (ua[v] - ub[v]) */
    
    movsd (%r9,%rax,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r9,%rax,8)
    
    inc %eax
    jmp .visc_loop
    
.skip_visc:
    /* Copy qp to prevp for next iteration */
    lea -160(%rbp), %rsi
    lea -224(%rbp), %rdi
    mov $7, %rcx
.copy_prevp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_prevp
    
    jmp .next_iter
    
.skip_flux_calc:
    /* Still need to copy qp to prevp */
    lea -160(%rbp), %rsi
    lea -224(%rbp), %rdi
    mov $7, %rcx
.copy_prevp2:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_prevp2
    
.next_iter:
    inc %rax
    jmp .loop_main
    
.done_loop:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Internal helper: cons(q, u) - q in rdi, u in rsi */
.cons_internal:
    push %rbp
    mov %rsp, %rbp
    
    /* u[0] = q[DENS] */
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    /* u[1] = q[DENS] * q[VELX] */
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    
    /* u[2] = q[DENS] * q[VELY] */
    movsd (%rdi), %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    
    /* u[3] = q[DENS] * q[VELZ] */
    movsd (%rdi), %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    
    /* u[4] = 0.5 * q[DENS] * (q[VELX]^2 + q[VELY]^2 + q[VELZ]^2) + q[RHOE] */
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0       /* VELX^2 */
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1       /* VELY^2 */
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1       /* VELZ^2 */
    addsd %xmm1, %xmm0
    
    movsd .point_five(%rip), %xmm1
    mulsd %xmm1, %xmm0       /* 0.5 * sum */
    
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0       /* 0.5 * DENS * sum */
    
    movsd 48(%rdi), %xmm1
    addsd %xmm1, %xmm0       /* + q[RHOE] */
    
    movsd %xmm0, 32(%rsi)
    
    pop %rbp
    ret

/* flattening(q, i) - q in rdi, i in rsi, result in xmm0 */
.flattening_internal:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    /* Compute base index for cell i */
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax           /* base of cell i */
    
    /* Get pressures: P(i), P(i+1), P(i-1), P(i+2), P(i-2) */
    movsd 32(%rax), %xmm0    /* P(i) */
    
    mov %rsi, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %rdi, %rcx
    movsd 32(%rcx), %xmm1    /* P(i+1) */
    
    mov %rsi, %rdx
    sub $1, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %rdi, %rdx
    movsd 32(%rdx), %xmm2    /* P(i-1) */
    
    /* dp = P(i+1) - P(i-1) */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, -8(%rbp)
    
    /* Get P(i+2) and P(i-2) */
    mov %rsi, %rcx
    add $2, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %rdi, %rcx
    movsd 32(%rcx), %xmm1    /* P(i+2) */
    
    mov %rsi, %rdx
    sub $2, %rdx
    add $3, %rdx
    imul $56, %rdx
    add %rdi, %rdx
    movsd 32(%rdx), %xmm2    /* P(i-2) */
    
    /* dp2 = P(i+2) - P(i-2) */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, -16(%rbp)
    
    /* Take absolute values */
    movsd -8(%rbp), %xmm0
    andpd .signmask_const(%rip), %xmm0  /* |dp| */
    movsd %xmm0, -8(%rbp)
    
    movsd -16(%rbp), %xmm0
    andpd .signmask_const(%rip), %xmm0  /* |dp2| */
    movsd %xmm0, -16(%rbp)
    
    /* b = |dp| / (|dp2| > 1e-99 ? |dp2| : 1e-99) */
    movsd -16(%rbp), %xmm0
    movsd .threshold_const(%rip), %xmm1
    cmpsd $5, %xmm0, %xmm1   /* xmm1 = (|dp2| < 1e-99) ? all-ones : 0 */
    movsd .threshold_const(%rip), %xmm2
    blendvpd %xmm1, %xmm2, %xmm0  /* max(|dp2|, 1e-99) */
    
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -24(%rbp)   /* b */
    
    /* Get cell i base again */
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    
    /* z = |dp| / (gamma * P(i)) */
    movsd -8(%rbp), %xmm0
    movsd 40(%rax), %xmm1    /* gamma */
    movsd 32(%rax), %xmm2    /* P(i) */
    mulsd %xmm1, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, -32(%rbp)   /* z */
    
    /* a = (0.85 - b) / 0.10 */
    movsd .const_0_85(%rip), %xmm0
    subsd -24(%rbp), %xmm0
    movsd .const_0_10(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    /* a = min(a, 1.0) */
    movsd .one_const(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    /* a = max(a, 0.0) */
    movsd .zero_const(%rip), %xmm1
    maxsd %xmm1, %xmm0
    
    movsd %xmm0, -40(%rbp)   /* a */
    
    /* f = 1.0 */
    movsd .one_const(%rip), %xmm0
    movsd %xmm0, -48(%rbp)
    
    /* Get cell i base */
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    
    /* if (V(i+1, VELX) < V(i, VELX)) */
    mov %rsi, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %rdi, %rcx
    
    movsd 8(%rcx), %xmm0     /* V(i+1, VELX) */
    movsd 8(%rax), %xmm1     /* V(i, VELX) */
    comisd %xmm1, %xmm0
    jae .flatten_return
    
    /* fz = (0.75 - z) / 0.50 */
    movsd .const_0_75(%rip), %xmm0
    subsd -32(%rbp), %xmm0
    movsd .const_0_50(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    /* fz = min(fz, 1.0) */
    movsd .one_const(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    /* f = max(a, fz) */
    movsd -40(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -48(%rbp)
    
.flatten_return:
    movsd -48(%rbp), %xmm0
    movsd .one_const(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    add $128, %rsp
    pop %rbp
    ret

/* reconstruct(q, c, f, smalldens, smallpres, qm, qp)
   rdi=q, rsi=c, xmm2=f, xmm3=smalldens, xmm4=smallpres, rcx=qm, r8=qp */
.reconstruct_internal:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    movsd %xmm2, -8(%rbp)    /* f */
    movsd %xmm3, -16(%rbp)   /* smalldens */
    movsd %xmm4, -24(%rbp)   /* smallpres */
    mov %rcx, -32(%rbp)      /* qm */
    mov %r8, -40(%rbp)       /* qp */
    
    /* Loop over 7 variables */
    xor %r9, %r9             /* v = 0 */
    
.recon_loop:
    cmp $7, %r9
    je .recon_done
    
    /* Get the 5 stencil values */
    mov %rsi, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm0  /* s0 */
    
    mov %rsi, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm1  /* s1 */
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm2  /* s2 */
    
    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm3  /* s3 */
    
    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm4  /* s4 */
    
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -72(%rbp)
    movsd %xmm4, -80(%rbp)
    
    /* Compute cp1, cp2, cp3 */
    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd -48(%rbp), %xmm0
    movsd .two_const(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    movsd -56(%rbp), %xmm1
    movsd .neg_seven(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    movsd .eleven_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .six_const(%rip), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -88(%rbp)   /* cp1 */
    
    /* cp2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd -56(%rbp), %xmm0
    movsd .neg_one_const(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    movsd -64(%rbp), %xmm1
    movsd .five_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -72(%rbp), %xmm1
    movsd .two_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .six_const(%rip), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -96(%rbp)   /* cp2 */
    
    /* cp3 = (2*s2 + 5*s3 - s4) / 6 */
    movsd -64(%rbp), %xmm0
    movsd .two_const(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    movsd -72(%rbp), %xmm1
    movsd .five_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd .neg_one_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .six_const(%rip), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -104(%rbp)  /* cp3 */
    
    /* cm1, cm2, cm3 similarly */
    /* cm1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd -48(%rbp), %xmm0
    movsd .neg_one_const(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    movsd -56(%rbp), %xmm1
    movsd .five_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -64(%rbp), %xmm1
    movsd .two_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .six_const(%rip), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -112(%rbp)  /* cm1 */
    
    /* cm2 = (2*s1 + 5*s2 - s3) / 6 */
    movsd -56(%rbp), %xmm0
    movsd .two_const(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    movsd -64(%rbp), %xmm1
    movsd .five_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -72(%rbp), %xmm1
    movsd .neg_one_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .six_const(%rip), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -120(%rbp)  /* cm2 */
    
    /* cm3 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd -64(%rbp), %xmm0
    movsd .eleven_const(%rip), %xmm5
    mulsd %xmm5, %xmm0
    
    movsd -72(%rbp), %xmm1
    movsd .neg_seven(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -80(%rbp), %xmm1
    movsd .two_const(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .six_const(%rip), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, -128(%rbp)  /* cm3 */
    
    /* Smoothness indicators - use simple approximation */
    movsd .one_const(%rip), %xmm0
    movsd %xmm0, -136(%rbp)  /* b1 = 1.0 */
    movsd %xmm0, -144(%rbp)  /* b2 = 1.0 */
    movsd %xmm0, -152(%rbp)  /* b3 = 1.0 */
    
    /* WENO weights: w1, w2, w3 for up */
    movsd .point_one(%rip), %xmm0
    movsd %xmm0, -160(%rbp)  /* w1 = 0.1 */
    movsd .point_six(%rip), %xmm0
    movsd %xmm0, -168(%rbp)  /* w2 = 0.6 */
    movsd .point_three(%rip), %xmm0
    movsd %xmm0, -176(%rbp)  /* w3 = 0.3 */
    
    /* sum = w1 + w2 + w3 = 1.0 */
    movsd .one_const(%rip), %xmm0
    movsd %xmm0, -184(%rbp)
    
    /* up = w1*cp1 + w2*cp2 + w3*cp3 = 0.1*cp1 + 0.6*cp2 + 0.3*cp3 */
    movsd -88(%rbp), %xmm0
    movsd .point_one(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -96(%rbp), %xmm1
    movsd .point_six(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -104(%rbp), %xmm1
    movsd .point_three(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)  /* up */
    
    /* WENO weights for um: w1=0.3, w2=0.6, w3=0.1 */
    /* um = 0.3*cm1 + 0.6*cm2 + 0.1*cm3 */
    movsd -112(%rbp), %xmm0
    movsd .point_three(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -120(%rbp), %xmm1
    movsd .point_six(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -128(%rbp), %xmm1
    movsd .point_one(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)  /* um */
    
    /* Apply flattening: um = f*um + (1-f)*s2 */
    movsd -8(%rbp), %xmm0    /* f */
    movsd -200(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd .one_const(%rip), %xmm2
    subsd %xmm0, %xmm2       /* 1-f */
    movsd -64(%rbp), %xmm0   /* s2 */
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)  /* um */
    
    /* up = f*up + (1-f)*s2 */
    movsd -8(%rbp), %xmm0    /* f */
    movsd -192(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd .one_const(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd -64(%rbp), %xmm0   /* s2 */
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)  /* up */
    
    /* Monotonicity check: if (up-s2)*(s2-um) <= 0 then um=up=s2 */
    movsd -192(%rbp), %xmm0  /* up */
    subsd -64(%rbp), %xmm0   /* up - s2 */
    
    movsd -64(%rbp), %xmm1   /* s2 */
    subsd -200(%rbp), %xmm1  /* s2 - um */
    
    mulsd %xmm0, %xmm1       /* (up-s2)*(s2-um) */
    
    movsd .zero_const(%rip), %xmm0
    comisd %xmm0, %xmm1
    jbe .mono_ok
    
    /* Set um = s2, up = s2 */
    movsd -64(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    movsd %xmm0, -192(%rbp)
    
.mono_ok:
    /* Store results */
    mov -32(%rbp), %rcx      /* qm */
    mov -40(%rbp), %r8       /* qp */
    
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%rcx,%r9,8)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, (%r8,%r9,8)
    
    inc %r9
    jmp .recon_loop
    
.recon_done:
    /* Apply small value constraints */
    mov -32(%rbp), %rcx      /* qm */
    mov -40(%rbp), %r8       /* qp */
    movsd -16(%rbp), %xmm3   /* smalldens */
    movsd -24(%rbp), %xmm4   /* smallpres */
    
    /* qm[DENS] */
    movsd (%rcx), %xmm0
    comisd %xmm3, %xmm0
    jae .skip_qm_dens
    movsd %xmm3, (%rcx)
.skip_qm_dens:
    
    /* qm[PRES] */
    movsd 32(%rcx), %xmm0
    comisd %xmm4, %xmm0
    jae .skip_qm_pres
    movsd %xmm4, 32(%rcx)
.skip_qm_pres:
    
    /* qp[DENS] */
    movsd (%r8), %xmm0
    comisd %xmm3, %xmm0
    jae .skip_qp_dens
    movsd %xmm3, (%r8)
.skip_qp_dens:
    
    /* qp[PRES] */
    movsd 32(%r8), %xmm0
    comisd %xmm4, %xmm0
    jae .skip_qp_pres
    movsd %xmm4, 32(%r8)
.skip_qp_pres:
    
    add $256, %rsp
    pop %rbp
    ret

/* riemann(L, R, hll, tiny, F)
   rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F */
.riemann_internal:
    push %rbp
    mov %rsp, %rbp
    sub $288, %rsp
    
    movsd %xmm0, -8(%rbp)    /* tiny */
    mov %rcx, -16(%rbp)      /* F */
    
    /* Check if any value too small */
    movsd (%rdi), %xmm0      /* L[DENS] */
    movsd (%rsi), %xmm1      /* R[DENS] */
    movsd %xmm0, %xmm2
    minsd %xmm1, %xmm2       /* min(L[DENS], R[DENS]) */
    
    movsd 32(%rdi), %xmm1    /* L[PRES] */
    minsd %xmm1, %xmm2
    
    movsd 32(%rsi), %xmm1    /* R[PRES] */
    minsd %xmm1, %xmm2
    
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm2
    jae .riemann_ok
    
    /* Return zero flux */
    mov -16(%rbp), %rcx
    movsd .zero_const(%rip), %xmm0
    movsd %xmm0, (%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    jmp .riemann_return
    
.riemann_ok:
    /* Compute conservative variables */
    mov %rdi, %rsi_save
    lea -96(%rbp), %rsi
    call .cons_internal      /* ul */
    
    mov %rsi_save, %rdi
    lea -144(%rbp), %rsi
    call .cons_internal      /* ur */
    
    /* Compute physical fluxes */
    mov %rdi, %rsi_save
    mov %rsi_save, %rdi
    lea -96(%rbp), %rsi
    lea -192(%rbp), %rdx
    call .phys_internal      /* fl */
    
    mov %rsi_save, %rdi
    lea -144(%rbp), %rsi
    lea -240(%rbp), %rdx
    call .phys_internal      /* fr */
    
    /* Wave speeds */
    movsd (%rdi), %xmm0      /* L[DENS] */
    movsd 40(%rdi), %xmm1    /* L[GAMC] */
    movsd 32(%rdi), %xmm2    /* L[PRES] */
    mulsd %xmm1, %xmm2       /* gamma * P */
    divsd %xmm0, %xmm2       /* (gamma*P)/dens */
    sqrtsd %xmm2, %xmm0      /* aL */
    movsd %xmm0, -248(%rbp)
    
    movsd (%rsi), %xmm0      /* R[DENS] */
    movsd 40(%rsi), %xmm1    /* R[GAMC] */
    movsd 32(%rsi), %xmm2    /* R[PRES] */
    mulsd %xmm1, %xmm2
    divsd %xmm0, %xmm2
    sqrtsd %xmm2, %xmm0      /* aR */
    movsd %xmm0, -256(%rbp)
    
    /* sl and sr */
    movsd 8(%rdi), %xmm0     /* L[VELX] */
    movsd -248(%rbp), %xmm1
    subsd %xmm1, %xmm0       /* L[VELX] - aL */
    
    movsd 8(%rsi), %xmm1     /* R[VELX] */
    movsd -256(%rbp), %xmm2
    subsd %xmm2, %xmm1       /* R[VELX] - aR */
    
    movsd %xmm0, %xmm2
    cmpsd $1, %xmm1, %xmm2   /* sl = min(...) */
    movsd %xmm0, %xmm3
    blendvpd %xmm2, %xmm1, %xmm3
    movsd %xmm3, -264(%rbp)
    
    movsd 8(%rdi), %xmm0
    movsd -248(%rbp), %xmm1
    addsd %xmm1, %xmm0       /* L[VELX] + aL */
    
    movsd 8(%rsi), %xmm1
    movsd -256(%rbp), %xmm2
    addsd %xmm2, %xmm1       /* R[VELX] + aR */
    
    movsd %xmm0, %xmm2
    cmpsd $6, %xmm1, %xmm2   /* sr = max(...) */
    movsd %xmm0, %xmm3
    blendvpd %xmm2, %xmm1, %xmm3
    movsd %xmm3, -272(%rbp)
    
    /* Simple HLL flux */
    movsd -264(%rbp), %xmm0  /* sl */
    movsd -272(%rbp), %xmm1  /* sr */
    
    movsd .zero_const(%rip), %xmm2
    comisd %xmm2, %xmm0
    jle .check_sr
    
    /* sl > 0: use left flux */
    mov -16(%rbp), %rcx
    lea -192(%rbp), %rsi
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%rsi), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd 16(%rsi), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd 24(%rsi), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp .riemann_return
    
.check_sr:
    movsd -272(%rbp), %xmm0  /* sr */
    comisd .zero_const(%rip), %xmm0
    jge .hll_average
    
    /* sr < 0: use right flux */
    mov -16(%rbp), %rcx
    lea -240(%rbp), %rsi
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%rsi), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd 16(%rsi), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd 24(%rsi), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp .riemann_return
    
.hll_average:
    /* F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl) */
    movsd -272(%rbp), %xmm0  /* sr */
    movsd -264(%rbp), %xmm1  /* sl */
    subsd %xmm1, %xmm0       /* sr - sl */
    movsd %xmm0, -280(%rbp)
    
    mov -16(%rbp), %rcx
    xor %rax, %rax
.hll_loop:
    cmp $5, %rax
    jge .riemann_return
    
    movsd -272(%rbp), %xmm0  /* sr */
    movsd -192(%rbp,%rax,8), %xmm1  /* fl[v] */
    mulsd %xmm1, %xmm0
    
    movsd -264(%rbp), %xmm1  /* sl */
    movsd -240(%rbp,%rax,8), %xmm2  /* fr[v] */
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -272(%rbp), %xmm1  /* sr */
    movsd -264(%rbp), %xmm2  /* sl */
    mulsd %xmm2, %xmm1
    
    movsd -144(%rbp,%rax,8), %xmm2  /* ur[v] */
    movsd -96(%rbp,%rax,8), %xmm3   /* ul[v] */
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    addsd %xmm1, %xmm0
    divsd -280(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %rax
    jmp .hll_loop
    
.riemann_return:
    add $288, %rsp
    pop %rbp
    ret

/* phys(q, u, f) - q in rdi, u in rsi, f in rdx */
.phys_internal:
    push %rbp
    mov %rsp, %rbp
    
    /* un = q[VELX] */
    movsd 8(%rdi), %xmm0
    
    /* f[v] = u[v] * un for v in 0..4 */
    xor %rax, %rax
.phys_loop:
    cmp $5, %rax
    jge .phys_momentum
    
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    
    inc %rax
    jmp .phys_loop
    
.phys_momentum:
    /* f[1] = f[1] + q[PRES] */
    movsd 8(%rdx), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rdx)
    
    /* f[4] = (u[4] + q[PRES]) * un */
    movsd 32(%rsi), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%rdx)
    
    pop %rbp
    ret

/* Constants section */
.data
.align 8
.zero_const:         .quad 0x0000000000000000
.one_const:          .quad 0x3ff0000000000000
.two_const:          .quad 0x4000000000000000
.five_const:         .quad 0x4014000000000000
.six_const:          .quad 0x4018000000000000
.eleven_const:       .quad 0x4026000000000000
.neg_one_const:      .quad 0xbff0000000000000
.neg_seven:          .quad 0xc01c000000000000
.point_one:          .quad 0x3fb999999999999a
.point_three:        .quad 0x3fd3333333333333
.point_six:          .quad 0x3fe3333333333333
.point_five:         .quad 0x3fe0000000000000
.const_0_10:         .quad 0x3fb999999999999a
.const_0_50:         .quad 0x3fe0000000000000
.const_0_75:         .quad 0x3fe8000000000000
.const_0_85:         .quad 0x3feb333333333333
.threshold_const:    .quad 0x3b50000000000000
.signmask_const:     .quad 0x7fffffffffffffff
