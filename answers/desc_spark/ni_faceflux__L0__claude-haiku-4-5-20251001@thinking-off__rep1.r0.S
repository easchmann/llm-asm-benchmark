/* x86-64 assembly implementation of ni_faceflux */
.text
.globl ni_faceflux

/* 
   Calling convention (System V AMD64 ABI):
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   r8 = tiny
   r9 = smalldens
   stack: smallpres (8 bytes at rsp), cvisc (8 bytes at rsp+8), flux (8 bytes at rsp+16)
*/

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments stored at known offsets */
    mov %rdi, -8(%rbp)      /* n */
    mov %rsi, -16(%rbp)     /* q */
    mov %rdx, -24(%rbp)     /* shock */
    mov %rcx, -32(%rbp)     /* hybrid */
    movsd %xmm0, -40(%rbp)  /* tiny */
    movsd %xmm1, -48(%rbp)  /* smalldens */
    movsd %xmm2, -56(%rbp)  /* smallpres */
    movsd %xmm3, -64(%rbp)  /* cvisc */
    
    /* Get flux, smallpres from stack */
    mov 32(%rbp), %rax      /* flux */
    mov %rax, -72(%rbp)
    
    /* Allocate space for local arrays */
    /* prevp[7] at -120(%rbp), qm[7] at -168(%rbp), qp[7] at -216(%rbp) */
    
    mov -8(%rbp), %r12      /* n */
    mov -16(%rbp), %r13     /* q */
    mov -24(%rbp), %r14     /* shock */
    
    /* Loop counter c from -1 to n */
    mov $-1, %r15           /* c = -1 */
    
.loop_start:
    cmp %r12, %r15          /* c <= n ? */
    jg .loop_end
    
    /* Call flattening(q, c) */
    /* Result will be in xmm0 */
    mov %r15, %rdi          /* i = c */
    lea -120(%rbp), %rax    /* prevp address for storing results */
    call .flattening_impl
    movsd %xmm0, -224(%rbp) /* store flattening result */
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov %r15, %rdi          /* i = c */
    movsd -224(%rbp), %xmm0 /* f */
    movsd -48(%rbp), %xmm1  /* smalldens */
    movsd -56(%rbp), %xmm2  /* smallpres */
    lea -168(%rbp), %rax    /* qm */
    mov %rax, -232(%rbp)
    lea -216(%rbp), %rax    /* qp */
    mov %rax, -240(%rbp)
    call .reconstruct_impl
    
    /* if (c >= 0) */
    cmp $0, %r15
    jl .skip_riemann
    
    /* Compute F = flux + 5 * c */
    mov -72(%rbp), %rax     /* flux */
    mov %r15, %rbx
    imul $5, %rbx
    imul $8, %rbx
    add %rbx, %rax          /* F address */
    mov %rax, -248(%rbp)
    
    /* Call riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) */
    lea -120(%rbp), %rdi    /* L = prevp */
    lea -168(%rbp), %rsi    /* R = qm */
    mov -32(%rbp), %rcx     /* hybrid */
    mov %r15, %rbx
    add $1, %rbx
    mov (%r14, %rbx, 8), %r8d  /* shock[c+1] */
    mov (%r14, %r15, 8), %r9d  /* shock[c] */
    or %r8d, %r9d
    and %ecx, %r9d          /* hybrid && (shock[c] || shock[c+1]) */
    movsd -40(%rbp), %xmm0  /* tiny */
    mov -248(%rbp), %rax    /* F */
    mov %rax, -256(%rbp)
    call .riemann_impl
    
    /* Handle cvisc */
    movsd -64(%rbp), %xmm0  /* cvisc */
    ucomisd .LC0(%rip), %xmm0  /* compare with 0.0 */
    je .skip_cvisc
    
    /* Get cells c-1 and c */
    mov %r15, %rax
    sub $1, %rax            /* c-1 */
    add $3, %rax            /* (c-1)+3 = c+2 */
    imul $7, %rax
    imul $8, %rax
    add %r13, %rax
    mov %rax, -264(%rbp)    /* a = &Q(c-1, 0) */
    
    mov %r15, %rax
    add $3, %rax            /* c+3 */
    imul $7, %rax
    imul $8, %rax
    add %r13, %rax
    mov %rax, -272(%rbp)    /* b = &Q(c, 0) */
    
    /* Compute d = a[VELX] - b[VELX] */
    mov -264(%rbp), %rax
    movsd 8(%rax), %xmm1    /* a[VELX] */
    mov -272(%rbp), %rax
    movsd 8(%rax), %xmm2    /* b[VELX] */
    subsd %xmm2, %xmm1
    
    /* nu = cvisc * (d > 0.0 ? d : 0.0) */
    xorpd %xmm2, %xmm2
    movsd -64(%rbp), %xmm0  /* cvisc */
    comisd %xmm1, %xmm2     /* 0.0 vs d */
    jb .d_positive
    xorpd %xmm1, %xmm1
.d_positive:
    mulsd %xmm1, %xmm0      /* nu */
    
    /* cons(a, ua) and cons(b, ub) - store in local arrays */
    mov -264(%rbp), %rdi    /* a */
    lea -280(%rbp), %rsi    /* ua */
    call .cons_impl
    
    mov -272(%rbp), %rdi    /* b */
    lea -312(%rbp), %rsi    /* ub */
    call .cons_impl
    
    /* Apply viscous flux: F[v] += nu * (ua[v] - ub[v]) for v in 0..4 */
    mov -248(%rbp), %r8     /* F */
    lea -280(%rbp), %r9     /* ua */
    lea -312(%rbp), %r10    /* ub */
    
    mov $0, %r11
.visc_loop:
    cmp $5, %r11
    jge .skip_cvisc
    
    mov %r11, %rax
    imul $8, %rax
    movsd (%r9, %rax), %xmm1  /* ua[v] */
    movsd (%r10, %rax), %xmm2 /* ub[v] */
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1      /* nu * (ua[v] - ub[v]) */
    movsd (%r8, %rax), %xmm2  /* F[v] */
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rax)
    
    inc %r11
    jmp .visc_loop
    
.skip_cvisc:
    
.skip_riemann:
    
    /* Copy qp to prevp: for(int v = 0; v < 7; v++) prevp[v] = qp[v] */
    lea -120(%rbp), %rdi    /* prevp */
    lea -216(%rbp), %rsi    /* qp */
    mov $0, %rcx
.copy_loop:
    cmp $7, %rcx
    jge .copy_done
    movsd (%rsi, %rcx, 8), %xmm0
    movsd %xmm0, (%rdi, %rcx, 8)
    inc %rcx
    jmp .copy_loop
    
.copy_done:
    inc %r15
    jmp .loop_start
    
.loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

/* Helper implementations */

.flattening_impl:
    /* rdi = i, returns result in xmm0 */
    /* Compute flattening(q, i) */
    push %rbx
    push %r12
    
    mov %rdi, %r12
    mov -16(%rbp), %rax     /* q */
    
    /* dp = Q(i+1, PRES) - Q(i-1, PRES) */
    mov %r12, %rbx
    add $4, %rbx            /* i+1 */
    add $3, %rbx            /* +3 for guard cells */
    imul $7, %rbx
    imul $8, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm0   /* Q(i+1, PRES) at offset 40 (5*8) */
    
    mov %r12, %rbx
    sub $1, %rbx            /* i-1 */
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm1   /* Q(i-1, PRES) */
    subsd %xmm1, %xmm0      /* dp */
    
    /* Absolute value of dp */
    movsd %xmm0, %xmm2
    xorpd %xmm1, %xmm1
    comisd %xmm2, %xmm1
    jbe .dp_positive
    xorpd %xmm0, %xmm0
    subsd %xmm2, %xmm0
.dp_positive:
    movsd %xmm0, -288(%rbp) /* dp (absolute) */
    
    /* Similar for dp2 */
    mov %r12, %rbx
    add $5, %rbx            /* i+2 */
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm0
    
    mov %r12, %rbx
    sub $2, %rbx            /* i-2 */
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %rax, %rbx
    movsd 40(%rbx), %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm0, %xmm2
    xorpd %xmm1, %xmm1
    comisd %xmm2, %xmm1
    jbe .dp2_positive
    xorpd %xmm0, %xmm0
    subsd %xmm2, %xmm0
.dp2_positive:
    movsd %xmm0, -296(%rbp) /* dp2 (absolute) */
    
    /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
    movsd -296(%rbp), %xmm1
    mov $.LC1(%rip), %rax
    movsd (%rax), %xmm0     /* 1e-99 */
    comisd %xmm0, %xmm1
    jbe .use_tiny_dp2
    movsd %xmm1, %xmm0
.use_tiny_dp2:
    movsd -288(%rbp), %xmm1 /* dp */
    divsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp) /* b */
    
    /* z = dp / (Q(i, GAMC) * Q(i, PRES)) */
    mov %r12, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %rax, %rbx
    movsd 48(%rbx), %xmm0   /* Q(i, GAMC) at offset 48 */
    movsd 40(%rbx), %xmm1   /* Q(i, PRES) */
    mulsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1 /* dp */
    divsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp) /* z - reusing space */
    
    /* a = (0.85 - b) / 0.10 */
    mov $.LC2(%rip), %rax
    movsd (%rax), %xmm0     /* 0.85 */
    movsd -304(%rbp), %xmm1 /* b */
    subsd %xmm1, %xmm0
    mov $.LC3(%rip), %rax
    movsd (%rax), %xmm1     /* 0.10 */
    divsd %xmm1, %xmm0
    
    /* a = a < 1.0 ? a : 1.0 */
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm1     /* 1.0 */
    comisd %xmm1, %xmm0
    jbe .a_ok
    movsd %xmm1, %xmm0
.a_ok:
    /* a = a > 0.0 ? a : 0.0 */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .a_ok2
    xorpd %xmm0, %xmm0
.a_ok2:
    movsd %xmm0, -320(%rbp) /* a */
    
    /* f = 1.0 */
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm0     /* 1.0 */
    
    /* if Q(i+1, VELX) < Q(i, VELX) */
    mov %r12, %rbx
    add $4, %rbx            /* i+1 */
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add -16(%rbp), %rbx
    movsd 8(%rbx), %xmm1    /* Q(i+1, VELX) */
    
    mov %r12, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add -16(%rbp), %rbx
    movsd 8(%rbx), %xmm2    /* Q(i, VELX) */
    
    comisd %xmm2, %xmm1
    jae .skip_flat_comp
    
    /* fz = (0.75 - z) / 0.50 */
    mov $.LC5(%rip), %rax
    movsd (%rax), %xmm1     /* 0.75 */
    movsd -312(%rbp), %xmm2 /* z */
    subsd %xmm2, %xmm1
    mov $.LC6(%rip), %rax
    movsd (%rax), %xmm2     /* 0.50 */
    divsd %xmm2, %xmm1
    
    /* fz = fz < 1.0 ? fz : 1.0 */
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm2
    comisd %xmm2, %xmm1
    jbe .fz_ok
    movsd %xmm2, %xmm1
.fz_ok:
    /* f = a > fz ? a : fz */
    movsd -320(%rbp), %xmm0 /* a */
    comisd %xmm1, %xmm0
    ja .use_a
    movsd %xmm1, %xmm0
    jmp .skip_flat_comp
.use_a:
    movsd -320(%rbp), %xmm0 /* a */
    
.skip_flat_comp:
    /* f = f < 1.0 ? f : 1.0 */
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    jbe .flat_done
    movsd %xmm1, %xmm0
    
.flat_done:
    pop %r12
    pop %rbx
    ret

.reconstruct_impl:
    /* rdi = i, xmm0 = f, xmm1 = smalldens, xmm2 = smallpres */
    /* qm and qp pointers in -232(%rbp) and -240(%rbp) */
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12          /* i */
    movsd %xmm0, -288(%rbp) /* f */
    movsd %xmm1, -296(%rbp) /* smalldens */
    movsd %xmm2, -304(%rbp) /* smallpres */
    
    mov -232(%rbp), %r13    /* qm pointer */
    mov -240(%rbp), %rax
    mov %rax, -312(%rbp)    /* qp pointer */
    
    /* Loop over v = 0 to 6 */
    mov $0, %r8             /* v */
    
.rec_v_loop:
    cmp $7, %r8
    jge .rec_v_done
    
    /* Get s0, s1, s2, s3, s4 for this v */
    mov %r12, %rax
    sub $2, %rax            /* i-2 */
    add $3, %rax            /* +3 */
    imul $7, %rax
    imul $8, %rax
    add -16(%rbp), %rax
    mov %r8, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm0  /* s0 = Q(i-2, v) */
    
    mov %r12, %rax
    sub $1, %rax            /* i-1 */
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx), %xmm1  /* s1 */
    
    mov %r12, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx), %xmm2  /* s2 */
    
    mov %r12, %rax
    add $1, %rax            /* i+1 */
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx), %xmm3  /* s3 */
    
    mov %r12, %rax
    add $2, %rax            /* i+2 */
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add -16(%rbp), %rax
    movsd (%rax, %rbx), %xmm4  /* s4 */
    
    /* Compute cp1, cp2, cp3 */
    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6.0 */
    movsd %xmm0, %xmm5
    mov $.LC7(%rip), %rax
    mulsd (%rax), %xmm5     /* 2*s0 */
    mov $.LC8(%rip), %rax
    movsd %xmm1, %xmm6
    mulsd (%rax), %xmm6     /* 7*s1 */
    subsd %xmm6, %xmm5      /* 2*s0 - 7*s1 */
    mov $.LC9(%rip), %rax
    movsd %xmm2, %xmm6
    mulsd (%rax), %xmm6     /* 11*s2 */
    addsd %xmm6, %xmm5      /* 2*s0 - 7*s1 + 11*s2 */
    mov $.LC10(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5      /* divide by 6.0 */
    movsd %xmm5, -320(%rbp) /* cp1 */
    
    /* cp2 = (-s1 + 5*s2 + 2*s3) / 6.0 */
    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5      /* -s1 */
    mov $.LC11(%rip), %rax
    movsd %xmm2, %xmm6
    mulsd (%rax), %xmm6     /* 5*s2 */
    addsd %xmm6, %xmm5
    mov $.LC7(%rip), %rax
    movsd %xmm3, %xmm6
    mulsd (%rax), %xmm6     /* 2*s3 */
    addsd %xmm6, %xmm5
    mov $.LC10(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -328(%rbp) /* cp2 */
    
    /* cp3 = (2*s2 + 5*s3 - s4) / 6.0 */
    mov $.LC7(%rip), %rax
    movsd %xmm2, %xmm5
    mulsd (%rax), %xmm5     /* 2*s2 */
    mov $.LC11(%rip), %rax
    movsd %xmm3, %xmm6
    mulsd (%rax), %xmm6     /* 5*s3 */
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5      /* -s4 */
    mov $.LC10(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -336(%rbp) /* cp3 */
    
    /* Compute cm1, cm2, cm3 */
    /* cm1 = (-s0 + 5*s1 + 2*s2) / 6.0 */
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    mov $.LC11(%rip), %rax
    movsd %xmm1, %xmm6
    mulsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    mov $.LC7(%rip), %rax
    movsd %xmm2, %xmm6
    mulsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    mov $.LC10(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -344(%rbp) /* cm1 */
    
    /* cm2 = (2*s1 + 5*s2 - s3) / 6.0 */
    mov $.LC7(%rip), %rax
    movsd %xmm1, %xmm5
    mulsd (%rax), %xmm5
    mov $.LC11(%rip), %rax
    movsd %xmm2, %xmm6
    mulsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mov $.LC10(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -352(%rbp) /* cm2 */
    
    /* cm3 = (11*s2 - 7*s3 + 2*s4) / 6.0 */
    mov $.LC9(%rip), %rax
    movsd %xmm2, %xmm5
    mulsd (%rax), %xmm5     /* 11*s2 */
    mov $.LC8(%rip), %rax
    movsd %xmm3, %xmm6
    mulsd (%rax), %xmm6     /* 7*s3 */
    subsd %xmm6, %xmm5
    mov $.LC7(%rip), %rax
    movsd %xmm4, %xmm6
    mulsd (%rax), %xmm6     /* 2*s4 */
    addsd %xmm6, %xmm5
    mov $.LC10(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -360(%rbp) /* cm3 */
    
    /* Compute smoothness indicators b1, b2, b3 */
    /* b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2 */
    mov $.LC7(%rip), %rax
    movsd %xmm1, %xmm5
    mulsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6      /* s0 - 2*s1 */
    addsd %xmm2, %xmm6
    movsd %xmm6, -368(%rbp) /* t */
    
    mov $.LC12(%rip), %rax
    movsd %xmm1, %xmm6
    mulsd (%rax), %xmm6
    movsd %xmm0, %xmm5
    subsd %xmm6, %xmm5      /* s0 - 4*s1 */
    mov $.LC13(%rip), %rax
    movsd %xmm2, %xmm6
    mulsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -376(%rbp) /* u */
    
    movsd -368(%rbp), %xmm5
    mulsd %xmm5, %xmm5      /* t*t */
    mov $.LC14(%rip), %rax
    movsd (%rax), %xmm6
    mulsd %xmm5, %xmm6      /* 13/12 * t*t */
    movsd -376(%rbp), %xmm5
    mulsd %xmm5, %xmm5      /* u*u */
    mov $.LC15(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm5, %xmm7      /* 0.25 * u*u */
    addsd %xmm7, %xmm6
    movsd %xmm6, -384(%rbp) /* b1 */
    
    /* b2: t = s1 - 2*s2 + s3, u = s1 - s3 */
    mov $.LC7(%rip), %rax
    movsd %xmm2, %xmm5
    mulsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm6, -368(%rbp) /* t */
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, -376(%rbp) /* u */
    
    movsd -368(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    mov $.LC14(%rip), %rax
    movsd (%rax), %xmm6
    mulsd %xmm5, %xmm6
    movsd -376(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    mov $.LC15(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -392(%rbp) /* b2 */
    
    /* b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4 */
    mov $.LC7(%rip), %rax
    movsd %xmm3, %xmm5
    mulsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -368(%rbp)
    
    mov $.LC13(%rip), %rax
    movsd %xmm2, %xmm5
    mulsd (%rax), %xmm5
    mov $.LC12(%rip), %rax
    movsd %xmm3, %xmm6
    mulsd (%rax), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -376(%rbp)
    
    movsd -368(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    mov $.LC14(%rip), %rax
    movsd (%rax), %xmm6
    mulsd %xmm5, %xmm6
    movsd -376(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    mov $.LC15(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -400(%rbp) /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -384(%rbp), %xmm5
    movsd -400(%rbp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6
    jbe .tau_positive
    xorpd %xmm5, %xmm5
    subsd -384(%rbp), %xmm5
    addsd -400(%rbp), %xmm5
.tau_positive:
    movsd %xmm5, -408(%rbp) /* tau */
    
    /* Update b1, b2, b3 with weights */
    movsd -384(%rbp), %xmm5
    mov $.LC16(%rip), %rax
    movsd (%rax), %xmm6     /* 1e-36 */
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    divsd %xmm5, %xmm6
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm5     /* 1.0 */
    addsd %xmm6, %xmm5
    movsd %xmm5, -384(%rbp) /* b1 updated */
    
    movsd -392(%rbp), %xmm5
    mov $.LC16(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    divsd %xmm5, %xmm6
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -392(%rbp) /* b2 updated */
    
    movsd -400(%rbp), %xmm5
    mov $.LC16(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    divsd %xmm5, %xmm6
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -400(%rbp) /* b3 updated */
    
    /* w1 = 0.1*b1, w2 = 0.6*b2, w3 = 0.3*b3; sum = w1+w2+w3 */
    mov $.LC17(%rip), %rax
    movsd (%rax), %xmm5     /* 0.1 */
    movsd -384(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -416(%rbp) /* w1 */
    
    mov $.LC18(%rip), %rax
    movsd (%rax), %xmm5     /* 0.6 */
    movsd -392(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -424(%rbp) /* w2 */
    
    mov $.LC19(%rip), %rax
    movsd (%rax), %xmm5     /* 0.3 */
    movsd -400(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -432(%rbp) /* w3 */
    
    movsd -416(%rbp), %xmm5
    addsd -424(%rbp), %xmm5
    addsd -432(%rbp), %xmm5
    movsd %xmm5, -440(%rbp) /* sum */
    
    /* up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3 */
    movsd -416(%rbp), %xmm5
    movsd -440(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd -320(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -424(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -328(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd -432(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -336(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, -448(%rbp) /* up */
    
    /* w1 = 0.3*b1, w2 = 0.6*b2, w3 = 0.1*b3; sum = w1+w2+w3 */
    mov $.LC19(%rip), %rax
    movsd (%rax), %xmm5     /* 0.3 */
    movsd -384(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -416(%rbp) /* w1 */
    
    mov $.LC18(%rip), %rax
    movsd (%rax), %xmm5     /* 0.6 */
    movsd -392(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -424(%rbp) /* w2 */
    
    mov $.LC17(%rip), %rax
    movsd (%rax), %xmm5     /* 0.1 */
    movsd -400(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -432(%rbp) /* w3 */
    
    movsd -416(%rbp), %xmm5
    addsd -424(%rbp), %xmm5
    addsd -432(%rbp), %xmm5
    movsd %xmm5, -440(%rbp) /* sum */
    
    /* um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3 */
    movsd -416(%rbp), %xmm5
    movsd -440(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd -344(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -424(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -352(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd -432(%rbp), %xmm5
    movsd -440(%rbp), %xmm7
    divsd %xmm7, %xmm5
    movsd -360(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, -456(%rbp) /* um */
    
    /* Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2 */
    movsd -288(%rbp), %xmm5 /* f */
    movsd -456(%rbp), %xmm6 /* um */
    mulsd %xmm5, %xmm6
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm7     /* 1.0 */
    subsd %xmm5, %xmm7      /* 1-f */
    movsd %xmm2, %xmm5      /* s2 */
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -456(%rbp) /* um */
    
    movsd -288(%rbp), %xmm5 /* f */
    movsd -448(%rbp), %xmm6 /* up */
    mulsd %xmm5, %xmm6
    mov $.LC4(%rip), %rax
    movsd (%rax), %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -448(%rbp) /* up */
    
    /* Check if (up - s2) * (s2 - um) <= 0 */
    movsd -448(%rbp), %xmm5 /* up */
    subsd %xmm2, %xmm5      /* up - s2 */
    movsd %xmm2, %xmm6      /* s2 */
    subsd -456(%rbp), %xmm6 /* s2 - um */
    mulsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm5, %xmm6
    ja .no_flat_limit
    
    /* Set um = up = s2 */
    movsd %xmm2, %xmm5
    movsd %xmm5, -456(%rbp) /* um */
    movsd %xmm5, -448(%rbp) /* up */
    
.no_flat_limit:
    
    /* Store qm[v] and qp[v] */
    movsd -456(%rbp), %xmm5
    mov %r13, %rax
    mov %r8, %rbx
    imul $8, %rbx
    movsd %xmm5, (%rax, %rbx)
    
    movsd -448(%rbp), %xmm5
    mov -312(%rbp), %rax
    movsd %xmm5, (%rax, %rbx)
    
    inc %r8
    jmp .rec_v_loop
    
.rec_v_done:
    
    /* Clamp densities and pressures */
    mov %r13, %rax          /* qm */
    movsd (%rax), %xmm0     /* qm[DENS] */
    movsd -296(%rbp), %xmm1 /* smalldens */
    comisd %xmm1, %xmm0
    jae .qm_dens_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
.qm_dens_ok:
    movsd 40(%rax), %xmm0   /* qm[PRES] at offset 40 */
    movsd -304(%rbp), %xmm1 /* smallpres */
    comisd %xmm1, %xmm0
    jae .qm_pres_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, 40(%rax)
.qm_pres_ok:
    
    mov -312(%rbp), %rax    /* qp */
    movsd (%rax), %xmm0     /* qp[DENS] */
    movsd -296(%rbp), %xmm1 /* smalldens */
    comisd %xmm1, %xmm0
    jae .qp_dens_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
.qp_dens_ok:
    movsd 40(%rax), %xmm0   /* qp[PRES] */
    movsd -304(%rbp), %xmm1 /* smallpres */
    comisd %xmm1, %xmm0
    jae .qp_pres_ok
    movsd %xmm1, %xmm0
    movsd %xmm0, 40(%rax)
.qp_pres_ok:
    
    pop %r13
    pop %r12
    pop %rbx
    ret

.riemann_impl:
    /* rdi = L, rsi = R, edx = hll (hybrid), xmm0 = tiny, rax = F pointer */
    push %rbx
    push %r12
    push %r13
    
    movsd %xmm0, -288(%rbp) /* tiny */
    mov %edx, -292(%rbp)    /* hll */
    mov %rax, -300(%rbp)    /* F pointer */
    
    mov %rdi, %r12          /* L */
    mov %rsi, %r13          /* R */
    
    /* Compute minimum of densities and pressures */
    movsd (%r12), %xmm0     /* L[DENS] */
    movsd (%r13), %xmm1     /* R[DENS] */
    comisd %xmm1, %xmm0
    jbe .l_dens_min
    movsd %xmm1, %xmm0
.l_dens_min:
    movsd 40(%r12), %xmm1   /* L[PRES] */
    comisd %xmm1, %xmm0
    jbe .l_pres_min
    movsd %xmm1, %xmm0
.l_pres_min:
    movsd 40(%r13), %xmm1   /* R[PRES] */
    comisd %xmm1, %xmm0
    jbe .m_ok
    movsd %xmm1, %xmm0
.m_ok:
    movsd %xmm0, -320(%rbp) /* m */
    
    /* Check if m < tiny */
    movsd -288(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .m_ok_cont
    
    /* Return zero flux */
    mov -300(%rbp), %rax    /* F */
    xorpd %xmm0, %xmm0
    mov $0, %rcx
.zero_flux_loop:
    cmp $5, %rcx
    jge .m_cont_end
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .zero_flux_loop
.m_cont_end:
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.m_ok_cont:
    
    /* Compute al, ar */
    movsd 48(%r12), %xmm0   /* L[GAMC] */
    movsd 40(%r12), %xmm1   /* L[PRES] */
    mulsd %xmm1, %xmm0
    movsd (%r12), %xmm1     /* L[DENS] */
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -328(%rbp) /* al */
    
    movsd 48(%r13), %xmm0   /* R[GAMC] */
    movsd 40(%r13), %xmm1   /* R[PRES] */
    mulsd %xmm1, %xmm0
    movsd (%r13), %xmm1     /* R[DENS] */
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -336(%rbp) /* ar */
    
    /* sl = min(L[VELX] - al, R[VELX] - ar) */
    movsd 8(%r12), %xmm0    /* L[VELX] */
    movsd -328(%rbp), %xmm1 /* al */
    subsd %xmm1, %xmm0
    movsd 8(%r13), %xmm1    /* R[VELX] */
    movsd -336(%rbp), %xmm2 /* ar */
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jbe .sl_ok
    movsd %xmm1, %xmm0
.sl_ok:
    movsd %xmm0, -344(%rbp) /* sl */
    
    /* sr = max(L[VELX] + al, R[VELX] + ar) */
    movsd 8(%r12), %xmm0    /* L[VELX] */
    movsd -328(%rbp), %xmm1 /* al */
    addsd %xmm1, %xmm0
    movsd 8(%r13), %xmm1    /* R[VELX] */
    movsd -336(%rbp), %xmm2 /* ar */
    addsd %xmm2, %xmm1
    comisd %xmm0, %xmm1
    jbe .sr_ok
    movsd %xmm1, %xmm0
.sr_ok:
    movsd %xmm0, -352(%rbp) /* sr */
    
    /* cons(L, ul) */
    mov %r12, %rdi
    lea -360(%rbp), %rsi    /* ul */
    call .cons_impl
    
    /* cons(R, ur) */
    mov %r13, %rdi
    lea -400(%rbp), %rsi    /* ur */
    call .cons_impl
    
    /* phys(L, ul, fl) */
    mov %r12, %rdi
    lea -360(%rbp), %rsi
    lea -440(%rbp), %rdx    /* fl */
    call .phys_impl
    
    /* phys(R, ur, fr) */
    mov %r13, %rdi
    lea -400(%rbp), %rsi
    lea -480(%rbp), %rdx    /* fr */
    call .phys_impl
    
    /* Check hll flag and apply appropriate scheme */
    cmp $0, -292(%rbp)
    je .not_hll
    
    /* HLL scheme */
    movsd -344(%rbp), %xmm0 /* sl */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .sl_positive
    
    /* sl <= 0 */
    movsd -352(%rbp), %xmm0 /* sr */
    comisd %xmm0, %xmm1
    ja .sr_negative
    
    /* sl <= 0 and sr >= 0 - HLL formula */
    movsd -352(%rbp), %xmm0 /* sr */
    movsd -440(%rbp), %xmm1 /* fl[0] */
    mulsd %xmm0, %xmm1
    movsd -344(%rbp), %xmm2 /* sl */
    movsd -480(%rbp), %xmm3 /* fr[0] */
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -352(%rbp), %xmm3 /* sr */
    movsd -344(%rbp), %xmm4 /* sl */
    mulsd %xmm4, %xmm3
    movsd -400(%rbp), %xmm4 /* ur[0] */
    movsd -360(%rbp), %xmm5 /* ul[0] */
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -352(%rbp), %xmm3 /* sr */
    movsd -344(%rbp), %xmm4 /* sl */
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, -520(%rbp) /* F[0] */
    jmp .hll_rest
    
.sr_negative:
    /* sr < 0 - use fr */
    movsd -480(%rbp), %xmm0
    movsd %xmm0, -520(%rbp) /* F[0] = fr[0] */
    jmp .hll_rest
    
.sl_positive:
    /* sl > 0 - use fl */
    movsd -440(%rbp), %xmm0
    movsd %xmm0, -520(%rbp) /* F[0] = fl[0] */
    
.hll_rest:
    /* Repeat for remaining components */
    mov $1, %rcx
.hll_comp_loop:
    cmp $5, %rcx
    jge .hll_done
    
    movsd -344(%rbp), %xmm0 /* sl */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .hll_sl_positive
    
    movsd -352(%rbp), %xmm0 /* sr */
    comisd %xmm0, %xmm1
    ja .hll_sr_negative
    
    /* HLL formula for component */
    movsd -352(%rbp), %xmm0 /* sr */
    mov %rcx, %rax
    imul $8, %rax
    movsd -440(%rbp)(%rax), %xmm1 /* fl[v] */
    mulsd %xmm0, %xmm1
    movsd -344(%rbp), %xmm2
    movsd -480(%rbp)(%rax), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -352(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -400(%rbp)(%rax), %xmm4
    movsd -360(%rbp)(%rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -352(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, -520(%rbp)(%rax)
    jmp .hll_next_comp
    
.hll_sr_negative:
    movsd -480(%rbp)(%rax), %xmm0
    movsd %xmm0, -520(%rbp)(%rax)
    jmp .hll_next_comp
    
.hll_sl_positive:
    movsd -440(%rbp)(%rax), %xmm0
    movsd %xmm0, -520(%rbp)(%rax)
    
.hll_next_comp:
    inc %rcx
    jmp .hll_comp_loop
    
.hll_done:
    jmp .riemann_copy_result
    
.not_hll:
    /* HLLC/exact solver */
    movsd -344(%rbp), %xmm0 /* sl */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .not_hll_sl_neg
    
    /* sl >= 0: use fl */
    mov $0, %rcx
.copy_fl_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -440(%rbp)(%rax), %xmm0
    movsd %xmm0, -520(%rbp)(%rax)
    inc %rcx
    jmp .copy_fl_loop
    
.not_hll_sl_neg:
    movsd -352(%rbp), %xmm0 /* sr */
    comisd %xmm0, %xmm1
    ja .not_hll_sr_neg
    
    /* sr < 0: use fr */
    mov $0, %rcx
.copy_fr_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -480(%rbp)(%rax), %xmm0
    movsd %xmm0, -520(%rbp)(%rax)
    inc %rcx
    jmp .copy_fr_loop
    
.not_hll_sr_neg:
    /* Compute star state */
    movsd (%r12), %xmm0     /* L[DENS] */
    movsd -344(%rbp), %xmm1 /* sl */
    movsd 8(%r12), %xmm2    /* L[VELX] */
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -544(%rbp) /* lm */
    
    movsd (%r13), %xmm0     /* R[DENS] */
    movsd -352(%rbp), %xmm1 /* sr */
    movsd 8(%r13), %xmm2    /* R[VELX] */
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -552(%rbp) /* rm */
    
    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm) */
    movsd -552(%rbp), %xmm0 /* rm */
    movsd 8(%r13), %xmm1    /* R[VELX] */
    mulsd %xmm1, %xmm0
    movsd -544(%rbp), %xmm1 /* lm */
    movsd 8(%r12), %xmm2    /* L[VELX] */
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%r12), %xmm1   /* L[PRES] */
    addsd %xmm1, %xmm0
    movsd 40(%r13), %xmm1   /* R[PRES] */
    subsd %xmm1, %xmm0
    movsd -552(%rbp), %xmm1
    movsd -544(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -560(%rbp) /* contact */
    
    /* pstar = lm * (contact - L[VELX]) + L[PRES] */
    movsd -560(%rbp), %xmm0 /* contact */
    movsd 8(%r12), %xmm1    /* L[VELX] */
    subsd %xmm1, %xmm0
    movsd -544(%rbp), %xmm1 /* lm */
    mulsd %xmm1, %xmm0
    movsd 40(%r12), %xmm1   /* L[PRES] */
    addsd %xmm1, %xmm0
    movsd %xmm0, -568(%rbp) /* pstar */
    
    /* Check if contact >= 0 */
    movsd -560(%rbp), %xmm0 /* contact */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .contact_negative
    
    /* contact >= 0: use left star state */
    mov %r12, %rdi          /* L */
    lea -360(%rbp), %rsi    /* ul */
    movsd -344(%rbp), %xmm0 /* sl (bound) */
    movsd -560(%rbp), %xmm1 /* contact */
    movsd -568(%rbp), %xmm2 /* pstar */
    lea -600(%rbp), %rdx    /* us */
    call .star_impl
    
    /* F = fl + sl * (us - ul) */
    mov $0, %rcx
.left_star_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -440(%rbp)(%rax), %xmm0 /* fl[v] */
    movsd -344(%rbp), %xmm1       /* sl */
    movsd -600(%rbp)(%rax), %xmm2 /* us[v] */
    movsd -360(%rbp)(%rax), %xmm3 /* ul[v] */
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -520(%rbp)(%rax)
    inc %rcx
    jmp .left_star_loop
    
.contact_negative:
    /* contact < 0: use right star state */
    mov %r13, %rdi          /* R */
    lea -400(%rbp), %rsi    /* ur */
    movsd -352(%rbp), %xmm0 /* sr (bound) */
    movsd -560(%rbp), %xmm1 /* contact */
    movsd -568(%rbp), %xmm2 /* pstar */
    lea -600(%rbp), %rdx    /* us */
    call .star_impl
    
    /* F = fr + sr * (us - ur) */
    mov $0, %rcx
.right_star_loop:
    cmp $5, %rcx
    jge .riemann_copy_result
    mov %rcx, %rax
    imul $8, %rax
    movsd -480(%rbp)(%rax), %xmm0 /* fr[v] */
    movsd -352(%rbp), %xmm1       /* sr */
    movsd -600(%rbp)(%rax), %xmm2 /* us[v] */
    movsd -400(%rbp)(%rax), %xmm3 /* ur[v] */
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -520(%rbp)(%rax)
    inc %rcx
    jmp .right_star_loop
    
.riemann_copy_result:
    mov -300(%rbp), %rax    /* F */
    mov $0, %rcx
.copy_result_loop:
    cmp $5, %rcx
    jge .riemann_done
    mov %rcx, %rbx
    imul $8, %rbx
    movsd -520(%rbp)(%rbx), %xmm0
    movsd %xmm0, (%rax, %rbx)
    inc %rcx
    jmp .copy_result_loop
    
.riemann_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

.cons_impl:
    /* rdi = q, rsi = u */
    /* u[0] = q[DENS] */
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    /* u[1] = q[DENS] * q[VELX] */
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsi)
    
    /* u[2] = q[DENS] * q[VELY] */
    movsd (%rdi), %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsi)
    
    /* u[3] = q[DENS] * q[VELZ] */
    movsd (%rdi), %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsi)
    
    /* u[4] = 0.5*q[DENS]*(q[VELX]^2+q[VELY]^2+q[VELZ]^2) + q[RHOE] */
    movsd 8(%rdi), %xmm0    /* VELX */
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1   /* VELY */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1   /* VELZ */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mov $.LC20(%rip), %rax
    movsd (%rax), %xmm1     /* 0.5 */
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1     /* DENS */
    mulsd %xmm1, %xmm0
    movsd 56(%rdi), %xmm1   /* RHOE at offset 56 */
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsi)
    
    ret

.phys_impl:
    /* rdi = q, rsi = u, rdx = f */
    /* un = q[VELX] */
    movsd 8(%rdi), %xmm5    /* un */
    
    /* f[0] = u[0] * un */
    movsd (%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdx)
    
    /* f[1] = u[1] * un + q[PRES] */
    movsd 8(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd 40(%rdi), %xmm1   /* PRES */
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rdx)
    
    /* f[2] = u[2] * un */
    movsd 16(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 16(%rdx)
    
    /* f[3] = u[3] * un */
    movsd 24(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 24(%rdx)
    
    /* f[4] = (u[4] + q[PRES]) * un */
    movsd 32(%rsi), %xmm0
    movsd 40(%rdi), %xmm1   /* PRES */
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rdx)
    
    ret

.star_impl:
    /* rdi = q, rsi = u, bound in xmm0, contact in xmm1, pstar in xmm2, rdx = us */
    /* un = q[VELX] */
    movsd 8(%rdi), %xmm3    /* un */
    
    /* numer = bound - un */
    subsd %xmm3, %xmm0
    
    /* denom = bound - contact */
    movsd 8(%rdi), %xmm4
    subsd %xmm1, %xmm4
    
    /* us[0] = q[DENS] * numer / denom */
    movsd (%rdi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    
    /* us[2] = u[2] * numer / denom */
    movsd 16(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 16(%rdx)
    
    /* us[3] = u[3] * numer / denom */
    movsd 24(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 24(%rdx)
    
    /* us[1] = us[0] * contact */
    movsd (%rdx), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rdx)
    
    /* us[4] = (u[4]*numer + pstar*contact - q[PRES]*un) / denom */
    movsd 32(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm2, %xmm6      /* pstar */
    mulsd %xmm1, %xmm6      /* pstar*contact */
    addsd %xmm6, %xmm5
    movsd 40(%rdi), %xmm6   /* PRES */
    movsd 8(%rdi), %xmm7    /* un */
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 32(%rdx)
    
    ret

/* Constants */
.section .rodata
.LC0: .double 0.0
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
