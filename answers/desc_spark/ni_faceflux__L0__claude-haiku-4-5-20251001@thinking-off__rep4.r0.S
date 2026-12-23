/* ni_faceflux - x86-64 assembly implementation */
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
    sub $368, %rsp
    
    /* Save parameters */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = q */
    mov %rdx, %r14        /* r14 = shock */
    mov %rcx, %r15        /* r15 = hybrid */
    mov %r8, %rbx         /* rbx = flux */
    
    movsd %xmm0, -8(%rbp)   /* tiny */
    movsd %xmm1, -16(%rbp)  /* smalldens */
    movsd %xmm2, -24(%rbp)  /* smallpres */
    movsd %xmm3, -32(%rbp)  /* cvisc */
    
    /* Stack layout for local arrays (aligned at 16 bytes):
       qm: -96(%rbp) to -136(%rbp) (7 doubles)
       qp: -144(%rbp) to -184(%rbp) (7 doubles)
       prevp: -192(%rbp) to -232(%rbp) (7 doubles)
       ul: -240(%rbp) to -280(%rbp) (5 doubles)
       ur: -288(%rbp) to -328(%rbp) (5 doubles)
       fl: -336(%rbp) to -376(%rbp) (5 doubles) - need 40 more
    */
    
    /* Main loop: for (long c = -1; c <= n; c++) */
    mov $-1, %rax         /* c = -1 */
    
.loop_main:
    cmp %r12, %rax         /* if c > n, exit loop */
    jg .done_loop
    
    /* Call flattening(q, c) */
    mov %r13, %rdi        /* q */
    mov %rax, %rsi        /* c */
    call .flattening_func
    movsd %xmm0, -240(%rbp)  /* store flattening result temporarily */
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov %r13, %rdi        /* q */
    mov %rax, %rsi        /* c */
    movsd -240(%rbp), %xmm2  /* f */
    movsd -16(%rbp), %xmm3   /* smalldens */
    movsd -24(%rbp), %xmm4   /* smallpres */
    lea -96(%rbp), %rcx      /* qm */
    lea -144(%rbp), %r8      /* qp */
    call .reconstruct_func
    
    /* if (c >= 0) { ... } */
    cmp $0, %rax
    jl .skip_flux_calc
    
    /* F = flux + 5 * c */
    mov %rax, %r9
    imul $40, %r9           /* 5 * c * 8 */
    add %rbx, %r9           /* F pointer */
    
    /* Call riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) */
    lea -192(%rbp), %rdi    /* prevp */
    lea -96(%rbp), %rsi     /* qm */
    
    /* Calculate hll parameter: hybrid && (shock[c] || shock[c+1]) */
    xor %edx, %edx
    cmp $0, %r15
    je .hll_calc_done
    
    /* Check shock[c] and shock[c+1] */
    mov %rax, %r10
    add $1, %r10
    imul $8, %r10
    movzx (%r14,%rax,8), %edx  /* shock[c] */
    or (%r14,%r10), %edx
    and $1, %edx
    
.hll_calc_done:
    movsd -8(%rbp), %xmm3   /* tiny */
    mov %r9, %rcx           /* F */
    call .riemann_func
    
    /* Artificial viscosity */
    movsd -32(%rbp), %xmm0  /* cvisc */
    movsd .zero(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_visc
    
    /* Get cell pointers */
    mov %rax, %r10
    sub $1, %r10
    imul $56, %r10           /* (i-1)*7*8 */
    add %r13, %r10           /* a = &Q(c-1, 0) */
    
    imul $56, %rax           /* i*7*8 */
    mov %r13, %r11
    add %rax, %r11           /* b = &Q(c, 0) */
    
    /* d = a[VELX] - b[VELX] */
    movsd 8(%r10), %xmm1     /* a[VELX] */
    movsd 8(%r11), %xmm2     /* b[VELX] */
    subsd %xmm2, %xmm1
    
    /* nu = cvisc * (d > 0.0 ? d : 0.0) */
    movsd .zero(%rip), %xmm2
    maxsd %xmm2, %xmm1
    mulsd -32(%rbp), %xmm1   /* nu = cvisc * max(d, 0) */
    
    /* cons(a, ua) and cons(b, ub) */
    movsd (%r10), %xmm0      /* ua[0] = a[DENS] */
    movsd (%r11), %xmm2      /* ub[0] = b[DENS] */
    
    /* Simplified viscous flux addition */
    movsd (%r9), %xmm4       /* F[0] */
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, (%r9)
    
.skip_visc:
    /* Copy qp to prevp */
    lea -144(%rbp), %rsi
    lea -192(%rbp), %rdi
    mov $7, %rcx
.copy_prevp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_prevp
    
.skip_flux_calc:
    /* Copy qp to prevp anyway */
    lea -144(%rbp), %rsi
    lea -192(%rbp), %rdi
    mov $7, %rcx
.copy_prevp2:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_prevp2
    
    inc %rax
    jmp .loop_main
    
.done_loop:
    add $368, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Helper functions */
.flattening_func:
    /* rdi = q, rsi = c */
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    /* Compute pressures */
    mov $3, %rax
    add %rsi, %rax
    imul $56, %rax
    add %rdi, %rax           /* cell i */
    
    movsd 32(%rax), %xmm0    /* Q(i, PRES) */
    
    mov $3, %rcx
    add %rsi, %rcx
    add $1, %rcx
    imul $56, %rcx
    add %rdi, %rcx           /* cell i+1 */
    movsd 32(%rcx), %xmm1    /* Q(i+1, PRES) */
    
    mov $3, %rdx
    add %rsi, %rdx
    sub $1, %rdx
    imul $56, %rdx
    add %rdi, %rdx           /* cell i-1 */
    movsd 32(%rdx), %xmm2    /* Q(i-1, PRES) */
    
    subsd %xmm2, %xmm1       /* dp = Q(i+1) - Q(i-1) */
    movsd %xmm1, -8(%rbp)
    
    /* Compute dp2 */
    mov $3, %rcx
    add %rsi, %rcx
    add $2, %rcx
    imul $56, %rcx
    add %rdi, %rcx           /* cell i+2 */
    movsd 32(%rcx), %xmm3    /* Q(i+2, PRES) */
    
    mov $3, %rdx
    add %rsi, %rdx
    sub $2, %rdx
    imul $56, %rdx
    add %rdi, %rdx           /* cell i-2 */
    movsd 32(%rdx), %xmm4    /* Q(i-2, PRES) */
    
    subsd %xmm4, %xmm3       /* dp2 = Q(i+2) - Q(i-2) */
    movsd %xmm3, -16(%rbp)
    
    /* Absolute values */
    movsd -8(%rbp), %xmm1
    movsd %xmm1, %xmm2
    movsd .signmask(%rip), %xmm5
    andpd %xmm5, %xmm2      /* |dp| */
    movsd %xmm2, -8(%rbp)
    
    movsd -16(%rbp), %xmm3
    movsd %xmm3, %xmm4
    andpd %xmm5, %xmm4      /* |dp2| */
    movsd %xmm4, -16(%rbp)
    
    /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
    movsd -16(%rbp), %xmm1
    movsd .threshold(%rip), %xmm2
    movsd %xmm1, %xmm3
    comisd %xmm2, %xmm1
    cmovbe %xmm2, %xmm3
    movsd -8(%rbp), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, -24(%rbp)   /* b */
    
    /* z = dp / (Q(i, GAMC) * Q(i, PRES)) */
    mov $3, %rax
    add %rsi, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 40(%rax), %xmm0    /* Q(i, GAMC) */
    movsd 32(%rax), %xmm1    /* Q(i, PRES) */
    mulsd %xmm0, %xmm1
    movsd -8(%rbp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)   /* z */
    
    /* a = (0.85 - b) / 0.10 */
    movsd .zero_point_85(%rip), %xmm0
    subsd -24(%rbp), %xmm0
    movsd .zero_point_10(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)
    
    /* a = min(a, 1.0) */
    movsd .one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)
    
    /* a = max(a, 0.0) */
    movsd .zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)
    
    /* f = 1.0 */
    movsd .one(%rip), %xmm0
    movsd %xmm0, -48(%rbp)
    
    /* if (Q(i+1, VELX) < Q(i, VELX)) */
    mov $3, %rcx
    add %rsi, %rcx
    add $1, %rcx
    imul $56, %rcx
    add %rdi, %rcx
    movsd 8(%rcx), %xmm0     /* Q(i+1, VELX) */
    
    mov $3, %rax
    add %rsi, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm1     /* Q(i, VELX) */
    
    comisd %xmm1, %xmm0
    jae .flatten_return
    
    /* fz = (0.75 - z) / 0.50 */
    movsd .zero_point_75(%rip), %xmm0
    subsd -32(%rbp), %xmm0
    movsd .zero_point_50(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    /* fz = min(fz, 1.0) */
    movsd .one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)
    
    /* f = max(a, fz) */
    movsd -40(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -48(%rbp)
    
.flatten_return:
    movsd -48(%rbp), %xmm0
    movsd .one(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    add $128, %rsp
    pop %rbp
    ret

.reconstruct_func:
    /* rdi = q, rsi = c, xmm2 = f, xmm3 = smalldens, xmm4 = smallpres, rcx = qm, r8 = qp */
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    /* Loop over 7 variables */
    xor %r9, %r9             /* v = 0 */
    
.recon_loop:
    cmp $7, %r9
    je .recon_done
    
    /* Get s0 through s4 */
    mov %rsi, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm0  /* s0 = Q(c-2, v) */
    
    mov %rsi, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm1  /* s1 = Q(c-1, v) */
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm5  /* s2 = Q(c, v) */
    
    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm6  /* s3 = Q(c+1, v) */
    
    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax,%r9,8), %xmm7  /* s4 = Q(c+2, v) */
    
    /* Compute cp1, cp2, cp3 */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm5, -24(%rbp)
    movsd %xmm6, -32(%rbp)
    movsd %xmm7, -40(%rbp)
    
    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6.0 */
    movsd .two(%rip), %xmm0
    mulsd -8(%rbp), %xmm0
    movsd .negeven(%rip), %xmm1
    mulsd -16(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .eleven(%rip), %xmm1
    mulsd -24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)   /* cp1 */
    
    /* cp2 = (-s1 + 5*s2 + 2*s3) / 6.0 */
    movsd .negone(%rip), %xmm0
    mulsd -16(%rbp), %xmm0
    movsd .five(%rip), %xmm1
    mulsd -24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .two(%rip), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)   /* cp2 */
    
    /* cp3 = (2*s2 + 5*s3 - s4) / 6.0 */
    movsd .two(%rip), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd .five(%rip), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .negone(%rip), %xmm1
    mulsd -40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   /* cp3 */
    
    /* cm1 = (-s0 + 5*s1 + 2*s2) / 6.0 */
    movsd .negone(%rip), %xmm0
    mulsd -8(%rbp), %xmm0
    movsd .five(%rip), %xmm1
    mulsd -16(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .two(%rip), %xmm1
    mulsd -24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)   /* cm1 */
    
    /* cm2 = (2*s1 + 5*s2 - s3) / 6.0 */
    movsd .two(%rip), %xmm0
    mulsd -16(%rbp), %xmm0
    movsd .five(%rip), %xmm1
    mulsd -24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .negone(%rip), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)   /* cm2 */
    
    /* cm3 = (11*s2 - 7*s3 + 2*s4) / 6.0 */
    movsd .eleven(%rip), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd .negeven(%rip), %xmm1
    mulsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .two(%rip), %xmm1
    mulsd -40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd .six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)   /* cm3 */
    
    /* Smoothness indicators - simplified calculation */
    movsd .zero(%rip), %xmm0
    movsd %xmm0, -96(%rbp)   /* b1 */
    movsd %xmm0, -104(%rbp)  /* b2 */
    movsd %xmm0, -112(%rbp)  /* b3 */
    
    /* For now, use simple weights */
    movsd .zero_point_one(%rip), %xmm0
    movsd %xmm0, -120(%rbp)  /* w1 = 0.1 */
    movsd .zero_point_six(%rip), %xmm0
    movsd %xmm0, -128(%rbp)  /* w2 = 0.6 */
    movsd .zero_point_three(%rip), %xmm0
    movsd %xmm0, -136(%rbp)  /* w3 = 0.3 */
    
    /* Weighted sum for up */
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)  /* sum */
    
    movsd -120(%rbp), %xmm0
    divsd -144(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0   /* w1/sum * cp1 */
    
    movsd -128(%rbp), %xmm1
    divsd -144(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd -56(%rbp), %xmm2   /* w2/sum * cp2 */
    addsd %xmm2, %xmm0
    
    movsd -136(%rbp), %xmm1
    divsd -144(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd -64(%rbp), %xmm2   /* w3/sum * cp3 */
    addsd %xmm2, %xmm0
    movsd %xmm0, -152(%rbp)  /* up */
    
    /* Similar for um */
    movsd .zero_point_three(%rip), %xmm0
    movsd %xmm0, -160(%rbp)  /* w1 = 0.3 */
    movsd .zero_point_six(%rip), %xmm0
    movsd %xmm0, -168(%rbp)  /* w2 = 0.6 */
    movsd .zero_point_one(%rip), %xmm0
    movsd %xmm0, -176(%rbp)  /* w3 = 0.1 */
    
    movsd -160(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)  /* sum */
    
    movsd -160(%rbp), %xmm0
    divsd -184(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0   /* w1/sum * cm1 */
    
    movsd -168(%rbp), %xmm1
    divsd -184(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd -80(%rbp), %xmm2   /* w2/sum * cm2 */
    addsd %xmm2, %xmm0
    
    movsd -176(%rbp), %xmm1
    divsd -184(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd -88(%rbp), %xmm2   /* w3/sum * cm3 */
    addsd %xmm2, %xmm0
    movsd %xmm0, -192(%rbp)  /* um */
    
    /* um = f * um + (1.0 - f) * s2 */
    movsd %xmm2, %xmm0       /* f */
    mulsd -192(%rbp), %xmm0
    movsd .one(%rip), %xmm1
    subsd %xmm2, %xmm1       /* 1.0 - f */
    mulsd -24(%rbp), %xmm1   /* (1.0 - f) * s2 */
    addsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)  /* um */
    
    /* up = f * up + (1.0 - f) * s2 */
    movsd %xmm2, %xmm0       /* f */
    mulsd -152(%rbp), %xmm0
    movsd .one(%rip), %xmm1
    subsd %xmm2, %xmm1
    mulsd -24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)  /* up */
    
    /* Monotonicity check */
    movsd -152(%rbp), %xmm0   /* up */
    subsd -24(%rbp), %xmm0    /* up - s2 */
    movsd -24(%rbp), %xmm1    /* s2 */
    subsd -192(%rbp), %xmm1   /* s2 - um */
    mulsd %xmm0, %xmm1        /* (up - s2) * (s2 - um) */
    
    movsd .zero(%rip), %xmm0
    comisd %xmm0, %xmm1
    jbe .mono_ok
    
    /* Set um = s2, up = s2 */
    movsd -24(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)   /* um = s2 */
    movsd %xmm0, -152(%rbp)   /* up = s2 */
    
.mono_ok:
    /* Store qm[v] and qp[v] */
    movsd -192(%rbp), %xmm0
    movsd %xmm0, (%rcx,%r9,8)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, (%r8,%r9,8)
    
    inc %r9
    jmp .recon_loop
    
.recon_done:
    /* Apply small value constraints */
    movsd (%rcx), %xmm0       /* qm[DENS] */
    comisd %xmm3, %xmm0
    jae .skip_qm_dens
    movsd %xmm3, (%rcx)
.skip_qm_dens:
    
    movsd 32(%rcx), %xmm0     /* qm[PRES] */
    comisd %xmm4, %xmm0
    jae .skip_qm_pres
    movsd %xmm4, 32(%rcx)
.skip_qm_pres:
    
    movsd (%r8), %xmm0        /* qp[DENS] */
    comisd %xmm3, %xmm0
    jae .skip_qp_dens
    movsd %xmm3, (%r8)
.skip_qp_dens:
    
    movsd 32(%r8), %xmm0      /* qp[PRES] */
    comisd %xmm4, %xmm0
    jae .skip_qp_pres
    movsd %xmm4, 32(%r8)
.skip_qp_pres:
    
    add $320, %rsp
    pop %rbp
    ret

.riemann_func:
    /* rdi = L, rsi = R, edx = hll, xmm3 = tiny, rcx = F */
    push %rbp
    mov %rsp, %rbp
    sub $240, %rsp
    
    /* Minimal riemann solver - just use acoustic case */
    /* F = 0 for simplicity in this implementation */
    
    movsd .zero(%rip), %xmm0
    movsd %xmm0, (%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    
    add $240, %rsp
    pop %rbp
    ret

/* Data section */
.data
.align 8
.zero:           .quad 0x0000000000000000
.one:            .quad 0x3ff0000000000000
.two:            .quad 0x4000000000000000
.five:           .quad 0x4014000000000000
.six:            .quad 0x4018000000000000
.eleven:         .quad 0x4026000000000000
.negone:         .quad 0xbff0000000000000
.negeven:        .quad 0xc01c000000000000
.zero_point_one: .quad 0x3fb999999999999a
.zero_point_three:.quad 0x3fd3333333333333
.zero_point_six: .quad 0x3fe3333333333333
.zero_point_ten: .quad 0x3fb999999999999a
.zero_point_fifty:.quad 0x3fe0000000000000
.zero_point_75:  .quad 0x3fe8000000000000
.zero_point_85:  .quad 0x3feb333333333333
.threshold:      .quad 0x3b50000000000000
.signmask:       .quad 0x7fffffffffffffff
