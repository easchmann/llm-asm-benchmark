.att_syntax
.global spark_faceflux

/* Constants */
.equ G, 4
.equ DENS, 0
.equ VELX, 1
.equ VELY, 2
.equ VELZ, 3
.equ PRES, 4
.equ GAMC, 5
.equ RHOE, 6

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $400, %rsp
    
    /* Save parameters */
    mov %rdi, %r12        /* n */
    mov %rsi, %r13        /* q */
    mov %rdx, %r14        /* shock */
    mov %rcx, %r15        /* hybrid */
    movsd %xmm0, -8(%rbp)  /* tiny */
    movsd %xmm1, -16(%rbp) /* smalldens */
    movsd %xmm2, -24(%rbp) /* smallpres */
    movsd %xmm3, -32(%rbp) /* cvisc */
    mov %r8, -40(%rbp)    /* flux pointer */
    
    /* Local arrays on stack:
       prevp: -120(%rbp) to -56(%rbp) (7 doubles)
       qm: -192(%rbp) to -128(%rbp) (7 doubles)
       qp: -264(%rbp) to -200(%rbp) (7 doubles)
    */
    
    mov $-1, %rbx        /* c = -1 */
    
.main_loop:
    cmp %r12, %rbx
    jg .main_loop_end
    
    /* Call flattening(q, c) - result in xmm0 */
    mov %r13, %rdi       /* q */
    mov %rbx, %rsi       /* i = c */
    call flattening_func
    movsd %xmm0, -48(%rbp) /* save flattening result */
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov %r13, %rdi       /* q */
    mov %rbx, %rsi       /* i = c */
    movsd -48(%rbp), %xmm0 /* f */
    movsd -16(%rbp), %xmm1 /* smalldens */
    movsd -24(%rbp), %xmm2 /* smallpres */
    mov $-192, %rcx      /* qm offset from rbp */
    mov $-264, %rdx      /* qp offset from rbp */
    call reconstruct_func
    
    cmp $0, %rbx
    jl .skip_riemann
    
    /* Riemann solver: prevp (from qp), qm, hybrid check, tiny, F */
    lea -120(%rbp), %rdi  /* prevp = L */
    lea -192(%rbp), %rsi  /* qm = R */
    
    /* Compute hll flag */
    xor %rdx, %rdx
    cmp $0, %r15
    je .no_hll_check
    mov (%r14, %rbx, 8), %rax      /* shock[c] */
    mov 8(%r14, %rbx, 8), %rcx     /* shock[c+1] */
    or %rcx, %rax
    and $1, %rax
    mov %rax, %rdx
.no_hll_check:
    movsd -8(%rbp), %xmm0 /* tiny */
    lea -72(%rbp), %rcx   /* F output buffer */
    call riemann_func
    
    /* Apply viscosity */
    mov %rbx, %rax
    add $G, %rax
    sub $1, %rax
    imul $56, %rax
    lea (%r13, %rax), %rsi  /* a = &Q(c-1, 0) */
    
    mov %rbx, %rax
    add $G, %rax
    imul $56, %rax
    lea (%r13, %rax), %rdi  /* b = &Q(c, 0) */
    
    movsd 8(%rdi), %xmm0   /* b[VELX] */
    movsd 8(%rsi), %xmm1   /* a[VELX] */
    subsd %xmm1, %xmm0     /* b[VELX] - a[VELX] */
    xorpd %xmm1, %xmm1
    movsd .LC_sign_mask, %xmm2
    xorpd %xmm2, %xmm0     /* negate by flipping sign bit */
    maxsd %xmm1, %xmm0     /* d = max(0, -(b[VELX] - a[VELX])) */
    
    movsd -32(%rbp), %xmm1 /* cvisc */
    mulsd %xmm0, %xmm1     /* avisc */
    
    /* Compute ea = 0.5*rL*(uL^2+vL^2+wL^2) + rhoe_L */
    movsd (%rsi), %xmm2    /* a[DENS] */
    movsd 8(%rsi), %xmm3
    movsd 16(%rsi), %xmm4
    movsd 24(%rsi), %xmm5
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd %xmm2, %xmm3
    movsd .LC2, %xmm4      /* 0.5 */
    mulsd %xmm4, %xmm3
    movsd 48(%rsi), %xmm4
    addsd %xmm4, %xmm3     /* ea */
    
    /* Compute eb */
    movsd (%rdi), %xmm2    /* b[DENS] */
    movsd 8(%rdi), %xmm4
    movsd 16(%rdi), %xmm5
    movsd 24(%rdi), %xmm6
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    mulsd %xmm2, %xmm4
    movsd .LC2, %xmm5      /* 0.5 */
    mulsd %xmm5, %xmm4
    movsd 48(%rdi), %xmm5
    addsd %xmm5, %xmm4     /* eb */
    
    /* Add viscosity to flux */
    lea -72(%rbp), %r10    /* F */
    
    /* F[0] += avisc * (a[DENS] - b[DENS]) */
    movsd (%rsi), %xmm2
    movsd (%rdi), %xmm5
    subsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd (%r10), %xmm2
    movsd %xmm2, (%r10)
    
    /* F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX]) */
    movsd (%rsi), %xmm2
    movsd 8(%rsi), %xmm5
    mulsd %xmm5, %xmm2
    movsd (%rdi), %xmm5
    movsd 8(%rdi), %xmm6
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd 8(%r10), %xmm2
    movsd %xmm2, 8(%r10)
    
    /* F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY]) */
    movsd (%rsi), %xmm2
    movsd 16(%rsi), %xmm5
    mulsd %xmm5, %xmm2
    movsd (%rdi), %xmm5
    movsd 16(%rdi), %xmm6
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd 16(%r10), %xmm2
    movsd %xmm2, 16(%r10)
    
    /* F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ]) */
    movsd (%rsi), %xmm2
    movsd 24(%rsi), %xmm5
    mulsd %xmm5, %xmm2
    movsd (%rdi), %xmm5
    movsd 24(%rdi), %xmm6
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm2
    mulsd %xmm1, %xmm2
    addsd 24(%r10), %xmm2
    movsd %xmm2, 24(%r10)
    
    /* F[4] += avisc * (ea - eb) */
    subsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    addsd 32(%r10), %xmm3
    movsd %xmm3, 32(%r10)
    
    /* Copy F to flux output */
    mov -40(%rbp), %rax    /* flux pointer */
    mov %rbx, %rcx
    imul $40, %rcx         /* 5 * 8 bytes */
    lea (%rax, %rcx), %r11 /* &flux[5*c] */
    
    mov $0, %r9d
.copy_flux_loop:
    cmp $5, %r9d
    jge .copy_flux_done
    movsd -72(%rbp, %r9, 8), %xmm0
    movsd %xmm0, (%r11, %r9, 8)
    inc %r9d
    jmp .copy_flux_loop
    
.copy_flux_done:
.skip_riemann:
    
    /* Copy qp to prevp */
    mov $0, %r9d
.copy_prevp_loop:
    cmp $7, %r9d
    jge .copy_prevp_done
    movsd -264(%rbp, %r9, 8), %xmm0
    movsd %xmm0, -120(%rbp, %r9, 8)
    inc %r9d
    jmp .copy_prevp_loop
    
.copy_prevp_done:
    inc %rbx
    jmp .main_loop
    
.main_loop_end:
    add $400, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* flattening(rdi=q, rsi=i) -> xmm0 */
flattening_func:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    
    movsd .LC3, %xmm0      /* m = 1.0 */
    mov %rsi, %rcx
    sub $1, %rcx           /* ii = i - 1 */
    
.flatten_ii_loop:
    cmp %rsi, %rcx
    jg .flatten_done
    
    /* dp = Q(ii+1, PRES) - Q(ii-1, PRES) */
    mov %rcx, %rax
    add $1, %rax
    add $G, %rax
    imul $56, %rax
    movsd 32(%rdi, %rax), %xmm1
    
    mov %rcx, %rax
    sub $1, %rax
    add $G, %rax
    imul $56, %rax
    movsd 32(%rdi, %rax), %xmm2
    
    subsd %xmm2, %xmm1     /* dp */
    movsd %xmm1, -8(%rbp)
    
    /* dp2 = Q(ii+2, PRES) - Q(ii-2, PRES) */
    mov %rcx, %rax
    add $2, %rax
    add $G, %rax
    imul $56, %rax
    movsd 32(%rdi, %rax), %xmm3
    
    mov %rcx, %rax
    sub $2, %rax
    add $G, %rax
    imul $56, %rax
    movsd 32(%rdi, %rax), %xmm4
    
    subsd %xmm4, %xmm3     /* dp2 */
    movsd %xmm3, -16(%rbp)
    
    /* ad = |dp|, ad2 = |dp2| */
    movsd -8(%rbp), %xmm5
    movsd -16(%rbp), %xmm6
    andpd .LC_abs_mask, %xmm5
    andpd .LC_abs_mask, %xmm6
    
    /* beta = ad / max(ad2, 1e-99) */
    movsd .LC5, %xmm7
    maxsd %xmm7, %xmm6
    divsd %xmm6, %xmm5     /* beta */
    movsd %xmm5, -24(%rbp)
    
    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    mov %rcx, %rax
    add $G, %rax
    imul $56, %rax
    movsd 40(%rdi, %rax), %xmm7  /* GAMC */
    movsd 32(%rdi, %rax), %xmm8  /* PRES */
    mulsd %xmm8, %xmm7
    andpd .LC_abs_mask, %xmm5    /* ad from before */
    divsd %xmm7, %xmm5          /* z */
    movsd %xmm5, -32(%rbp)
    
    /* f = clamp((0.85-beta)/0.1, 0, 1) */
    movsd .LC6, %xmm9      /* 0.85 */
    movsd -24(%rbp), %xmm10
    subsd %xmm10, %xmm9
    movsd .LC7, %xmm10     /* 0.1 */
    divsd %xmm10, %xmm9
    movsd .LC3, %xmm10
    minsd %xmm10, %xmm9
    xorpd %xmm10, %xmm10
    maxsd %xmm10, %xmm9    /* f */
    movsd %xmm9, -40(%rbp)
    
    /* Check velocity condition */
    mov %rcx, %rax
    add $1, %rax
    add $G, %rax
    imul $56, %rax
    movsd 8(%rdi, %rax), %xmm11  /* Q(ii+1, VELX) */
    
    mov %rcx, %rax
    sub $1, %rax
    add $G, %rax
    imul $56, %rax
    movsd 8(%rdi, %rax), %xmm12  /* Q(ii-1, VELX) */
    
    comisd %xmm12, %xmm11
    jae .flatten_else
    
    /* fz = clamp((0.75-z)/0.5, 0, 1) */
    movsd .LC8, %xmm9      /* 0.75 */
    movsd -32(%rbp), %xmm10
    subsd %xmm10, %xmm9
    movsd .LC9, %xmm10     /* 0.5 */
    divsd %xmm10, %xmm9
    movsd .LC3, %xmm10
    minsd %xmm10, %xmm9
    xorpd %xmm10, %xmm10
    maxsd %xmm10, %xmm9    /* fz */
    movsd -40(%rbp), %xmm10
    maxsd %xmm9, %xmm10
    movsd %xmm10, -40(%rbp)
    jmp .flatten_next_ii
    
.flatten_else:
    movsd .LC3, %xmm9
    movsd %xmm9, -40(%rbp)
    
.flatten_next_ii:
    movsd -40(%rbp), %xmm9
    minsd %xmm9, %xmm0
    inc %rcx
    cmp %rsi, %rcx
    jle .flatten_ii_loop
    
.flatten_done:
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret

/* reconstruct(rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rcx=qm_offset, rdx=qp_offset) */
reconstruct_func:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    sub $200, %rsp
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    mov %rcx, %r14         /* qm_offset */
    mov %rdx, %r15         /* qp_offset */
    mov %rdi, %r12         /* q */
    mov %rsi, %r13         /* i */
    
    mov $0, %rbx           /* v = 0 */
    
.recon_v_loop:
    cmp $7, %rbx
    jge .recon_v_done
    
    /* Get stencil values */
    mov %r13, %rax
    sub $2, %rax
    add $G, %rax
    imul $56, %rax
    add %rbx, %rax
    movsd (%r12, %rax), %xmm3  /* s0 */
    
    mov %r13, %rax
    sub $1, %rax
    add $G, %rax
    imul $56, %rax
    add %rbx, %rax
    movsd (%r12, %rax), %xmm4  /* s1 */
    
    mov %r13, %rax
    add $G, %rax
    imul $56, %rax
    add %rbx, %rax
    movsd (%r12, %rax), %xmm5  /* s2 */
    
    mov %r13, %rax
    add $1, %rax
    add $G, %rax
    imul $56, %rax
    add %rbx, %rax
    movsd (%r12, %rax), %xmm6  /* s3 */
    
    mov %r13, %rax
    add $2, %rax
    add $G, %rax
    imul $56, %rax
    add %rbx, %rax
    movsd (%r12, %rax), %xmm7  /* s4 */
    
    /* Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd %xmm3, %xmm8
    movsd .LC10, %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm8
    addsd %xmm5, %xmm8    /* t */
    
    movsd %xmm3, %xmm9
    movsd .LC11, %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm9
    movsd .LC12, %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm9    /* u */
    
    movsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm9, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC13, %xmm2
    mulsd %xmm2, %xmm0
    movsd .LC14, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0    /* b1 */
    movsd %xmm0, -32(%rbp)
    
    /* Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm4, %xmm8
    movsd .LC10, %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm8
    addsd %xmm6, %xmm8
    
    movsd %xmm4, %xmm9
    subsd %xmm6, %xmm9
    
    movsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm9, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC13, %xmm2
    mulsd %xmm2, %xmm0
    movsd .LC14, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0    /* b2 */
    movsd %xmm0, -40(%rbp)
    
    /* Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd %xmm5, %xmm8
    movsd .LC10, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm8
    addsd %xmm7, %xmm8
    
    movsd %xmm5, %xmm9
    movsd .LC12, %xmm0
    mulsd %xmm0, %xmm9
    movsd .LC11, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    movsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm9, %xmm1
    mulsd %xmm1, %xmm1
    movsd .LC13, %xmm2
    mulsd %xmm2, %xmm0
    movsd .LC14, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0    /* b3 */
    movsd %xmm0, -48(%rbp)
    
    /* tau = |b1 - b3| */
    movsd -32(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    subsd %xmm1, %xmm0
    andpd .LC_abs_mask, %xmm0
    movsd %xmm0, -56(%rbp)
    
    /* Compute weights */
    movsd -32(%rbp), %xmm0
    movsd .LC15, %xmm1
    addsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC3, %xmm0
    addsd %xmm1, %xmm0
    movsd .LC16, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -64(%rbp) /* a1 */
    
    movsd -40(%rbp), %xmm0
    movsd .LC15, %xmm1
    addsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC3, %xmm0
    addsd %xmm1, %xmm0
    movsd .LC17, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp) /* a2 */
    
    movsd -48(%rbp), %xmm0
    movsd .LC15, %xmm1
    addsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd .LC3, %xmm0
    addsd %xmm1, %xmm0
    movsd .LC18, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp) /* a3 */
    
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .LC3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp) /* inv */
    
    /* up stencil */
    movsd .LC1, %xmm0
    
    /* a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd -64(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm3, %xmm2
    movsd .LC19, %xmm8
    mulsd %xmm8, %xmm2
    movsd %xmm4, %xmm8
    movsd .LC20, %xmm9
    mulsd %xmm9, %xmm8
    subsd %xmm8, %xmm2
    movsd %xmm5, %xmm8
    movsd .LC21, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm0
    
    /* a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) */
    movsd -72(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm4, %xmm2
    movsd .LC22, %xmm8
    mulsd %xmm8, %xmm2
    xorpd %xmm8, %xmm8
    subsd %xmm2, %xmm8
    movsd %xmm5, %xmm2
    movsd .LC23, %xmm9
    mulsd %xmm9, %xmm2
    addsd %xmm2, %xmm8
    movsd %xmm6, %xmm2
    movsd .LC19, %xmm9
    mulsd %xmm9, %xmm2
    addsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    
    /* a3 * (2/6*s2 + 5/6*s3 - 1/6*s4) */
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm5, %xmm2
    movsd .LC19, %xmm8
    mulsd %xmm8, %xmm2
    movsd %xmm6, %xmm8
    movsd .LC23, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm2
    movsd %xmm7, %xmm8
    movsd .LC22, %xmm9
    mulsd %xmm9, %xmm8
    subsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0    /* up unflat */
    
    /* Apply flattening */
    movsd -8(%rbp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd .LC3, %xmm1
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm2, %xmm1    /* up final */
    movsd %xmm1, -96(%rbp)
    
    /* um stencil */
    movsd .LC1, %xmm0
    
    /* a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2) */
    movsd -64(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm3, %xmm2
    movsd .LC22, %xmm8
    mulsd %xmm8, %xmm2
    xorpd %xmm8, %xmm8
    subsd %xmm2, %xmm8
    movsd %xmm4, %xmm2
    movsd .LC23, %xmm9
    mulsd %xmm9, %xmm2
    addsd %xmm2, %xmm8
    movsd %xmm5, %xmm2
    movsd .LC19, %xmm9
    mulsd %xmm9, %xmm2
    addsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, %xmm0
    
    /* a2 * (2/6*s1 + 5/6*s2 - 1/6*s3) */
    movsd -72(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm4, %xmm2
    movsd .LC19, %xmm8
    mulsd %xmm8, %xmm2
    movsd %xmm5, %xmm8
    movsd .LC23, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm2
    movsd %xmm6, %xmm8
    movsd .LC22, %xmm9
    mulsd %xmm9, %xmm8
    subsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    /* a3 * (11/6*s2 - 7/6*s3 + 2/6*s4) */
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm5, %xmm2
    movsd .LC21, %xmm8
    mulsd %xmm8, %xmm2
    movsd %xmm6, %xmm8
    movsd .LC20, %xmm9
    mulsd %xmm9, %xmm8
    subsd %xmm8, %xmm2
    movsd %xmm7, %xmm8
    movsd .LC19, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0    /* um unflat */
    
    /* Apply flattening */
    movsd -8(%rbp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd .LC3, %xmm1
    movsd -8(%rbp), %xmm8
    subsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm2, %xmm1    /* um final */
    movsd %xmm1, -104(%rbp)
    
    /* Check monotonicity */
    movsd -96(%rbp), %xmm0
    movsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm5, %xmm1
    movsd -104(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .no_monotone_fix
    
    movsd %xmm5, %xmm0
    movsd %xmm0, -96(%rbp)
    movsd %xmm0, -104(%rbp)
    
.no_monotone_fix:
    /* Store qp and qm */
    mov %r15, %rax
    add %rbp, %rax
    movsd -96(%rbp), %xmm0
    movsd %xmm0, (%rax, %rbx, 8)
    
    mov %r14, %rax
    add %rbp, %rax
    movsd -104(%rbp), %xmm0
    movsd %xmm0, (%rax, %rbx, 8)
    
    inc %rbx
    jmp .recon_v_loop
    
.recon_v_done:
    /* Clamp densities and pressures */
    mov %r15, %rax
    add %rbp, %rax
    movsd (%rax), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 32(%rax), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
    mov %r14, %rax
    add %rbp, %rax
    movsd (%rax), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 32(%rax), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
    add $200, %rsp
    pop %rbx
    pop %rbp
    ret

/* riemann(rdi=L, rsi=R, rdx=hll, xmm0=tiny, rcx=F) */
riemann_func:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    push %rbx
    
    movsd %xmm0, -8(%rbp)
    mov %rdx, -16(%rbp)
    mov %rcx, -24(%rbp)
    
    /* Check trivial cases */
    movsd (%rdi), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .not_triv_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .triv_riemann
.not_triv_L:
    movsd (%rsi), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .not_triv_R
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .triv_riemann
.not_triv_R:
    movsd 32(%rsi), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .not_triv_pL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .triv_riemann
.not_triv_pL:
    movsd 32(%rsi), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .not_triv_pR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .triv_riemann
.not_triv_pR:
    
    /* Compute wave speeds */
    movsd 40(%rdi), %xmm0
    movsd 32(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -32(%rbp) /* cL */
    
    movsd 40(%rsi), %xmm0
    movsd 32(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -40(%rbp) /* cR */
    
    /* SL = min(uL - cL, uR - cR) */
    movsd 8(%rdi), %xmm0
    movsd -32(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1
    movsd -40(%rbp), %xmm2
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)
    
    /* SR = max(uL + cL, uR + cR) */
    movsd 8(%rdi), %xmm0
    movsd -32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1
    movsd -40(%rbp), %xmm2
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)
    
    /* Compute conservative vars and fluxes */
    /* u2L */
    movsd 8(%rdi), %xmm0
    movsd 16(%rdi), %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm0, %xmm0
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -64(%rbp)
    
    /* u2R */
    movsd 8(%rsi), %xmm0
    movsd 16(%rsi), %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm0, %xmm0
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -72(%rbp)
    
    /* Compute FL */
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp) /* FL[0] = rL*uL */
    
    movsd %xmm0, %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -88(%rbp) /* FL[1] */
    
    movsd -80(%rbp), %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp) /* FL[2] */
    
    movsd -80(%rbp), %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -104(%rbp) /* FL[3] */
    
    movsd (%rdi), %xmm0
    movsd .LC2, %xmm1
    movsd -64(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 48(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp) /* UL[4] */
    
    movsd -112(%rbp), %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp) /* FL[4] */
    
    /* Compute FR */
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp) /* FR[0] */
    
    movsd %xmm0, %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -136(%rbp) /* FR[1] */
    
    movsd -128(%rbp), %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -144(%rbp) /* FR[2] */
    
    movsd -128(%rbp), %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -152(%rbp) /* FR[3] */
    
    movsd (%rsi), %xmm0
    movsd .LC2, %xmm1
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 48(%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp) /* UR[4] */
    
    movsd -160(%rbp), %xmm0
    movsd 32(%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp) /* FR[4] */
    
    /* Use HLL solver (simplified, no HLLC for now) */
    movsd -48(%rbp), %xmm0 /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .riemann_check_sr
    
    /* SL > 0: copy FL */
    mov $0, %rbx
.riemann_copy_fl:
    cmp $5, %rbx
    jge .riemann_end
    movsd -80(%rbp, %rbx, 8), %xmm0
    mov -24(%rbp), %rax
    movsd %xmm0, (%rax, %rbx, 8)
    inc %rbx
    jmp .riemann_copy_fl
    
.riemann_check_sr:
    movsd -56(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .riemann_hll_middle
    
    /* SR < 0: copy FR */
    mov $0, %rbx
.riemann_copy_fr:
    cmp $5, %rbx
    jge .riemann_end
    movsd -128(%rbp, %rbx, 8), %xmm0
    mov -24(%rbp), %rax
    movsd %xmm0, (%rax, %rbx, 8)
    inc %rbx
    jmp .riemann_copy_fr
    
.riemann_hll_middle:
    movsd -56(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)
    
    mov $0, %rbx
.riemann_hll_loop:
    cmp $5, %rbx
    jge .riemann_end
    
    movsd -56(%rbp), %xmm0
    movsd -80(%rbp, %rbx, 8), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -48(%rbp), %xmm1
    movsd -128(%rbp, %rbx, 8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    
    /* Get U difference - simplified */
    cmp $0, %rbx
    jne .hll_skip_u0
    movsd -112(%rbp), %xmm1
    movsd (%rdi), %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    jmp .hll_div
.hll_skip_u0:
    cmp $4, %rbx
    jne .hll_div
    movsd -160(%rbp), %xmm1
    movsd -112(%rbp), %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
.hll_div:
    movsd -176(%rbp), %xmm1
    divsd %xmm1, %xmm0
    mov -24(%rbp), %rax
    movsd %xmm0, (%rax, %rbx, 8)
    inc %rbx
    jmp .riemann_hll_loop
    
.triv_riemann:
    mov $0, %rbx
.triv_loop:
    cmp $5, %rbx
    jge .riemann_end
    xorpd %xmm0, %xmm0
    mov -24(%rbp), %rax
    movsd %xmm0, (%rax, %rbx, 8)
    inc %rbx
    jmp .triv_loop
    
.riemann_end:
    pop %rbx
    add $320, %rsp
    pop %rbp
    ret

.LC1:    .double 0.0
.LC2:    .double 0.5
.LC3:    .double 1.0
.LC_abs_mask:    .quad 0x7fffffffffffffff
                 .quad 0x7fffffffffffffff
.LC_sign_mask:   .quad 0x8000000000000000
.LC5:    .double 1.0e-99
.LC6:    .double 0.85
.LC7:    .double 0.1
.LC8:    .double 0.75
.LC9:    .double 0.5
.LC10:   .double 2.0
.LC11:   .double 4.0
.LC12:   .double 3.0
.LC13:   .double 1.083333333333333
.LC14:   .double 0.25
.LC15:   .double 1.0e-36
.LC16:   .double 0.1
.LC17:   .double 0.6
.LC18:   .double 0.3
.LC19:   .double 0.333333333333333
.LC20:   .double 1.166666666666667
.LC21:   .double 1.833333333333333
.LC22:   .double 0.166666666666667
.LC23:   .double 0.833333333333333
