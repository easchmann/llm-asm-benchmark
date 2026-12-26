/* ni_faceflux.S */
.globl ni_faceflux

.text

/* Helper macros */
#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/* Arguments:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   r8  = tiny
   r9  = smalldens
   stack: smallpres, cvisc, flux
*/

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    movq %rdi, -8(%rbp)     /* n */
    movq %rsi, -16(%rbp)    /* q */
    movq %rdx, -24(%rbp)    /* shock */
    movl %ecx, -28(%rbp)    /* hybrid */
    movsd %xmm0, -40(%rbp)  /* tiny */
    movsd %xmm1, -48(%rbp)  /* smalldens */
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)  /* smallpres */
    movsd 24(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)  /* cvisc */
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)    /* flux */

    /* Reserve local arrays: prevp[7], qm[7], qp[7] */
    leaq -128(%rbp), %rbx   /* prevp starts at rbp-128 */
    leaq -184(%rbp), %r12   /* qm starts at rbp-184 */
    leaq -240(%rbp), %r13   /* qp starts at rbp-240 */

    /* Loop initialization: c = -1 */
    movq $-1, -80(%rbp)     /* c */

.loop_start:
    movq -80(%rbp), %rdi
    movq -16(%rbp), %rsi
    call flattening
    movsd %xmm0, -88(%rbp)  /* f */

    /* reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    movq -16(%rbp), %rdi
    movq -80(%rbp), %rsi
    movsd -88(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movq %r12, %rcx
    movq %r13, %r8
    call reconstruct

    /* if (c >= 0) */
    cmpq $0, -80(%rbp)
    jl .skip_flux

    /* riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) */
    movq %rbx, %rdi
    movq %r12, %rsi
    movl -28(%rbp), %eax
    testl %eax, %eax
    je .hll_false
    movq -24(%rbp), %rax
    movq -80(%rbp), %rcx
    movq (%rax,%rcx,8), %rdx
    movq 8(%rax,%rcx,8), %r8
    orq %r8, %rdx
    testq %rdx, %rdx
    jne .hll_true
.hll_false:
    xorl %edx, %edx
    jmp .hll_done
.hll_true:
    movl $1, %edx
.hll_done:
    movl %edx, %ecx
    movsd -40(%rbp), %xmm0
    movq -72(%rbp), %r8
    movq -80(%rbp), %rax
    leaq (%r8,%rax,40), %r9   /* F = flux + 5*c */
    call riemann

    /* if (cvisc != 0.0) */
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_visc

    /* compute visc */
    movq -16(%rbp), %rax
    movq -80(%rbp), %rcx
    leaq (%rax,%rcx,56), %rdx   /* a = &Q(c-1,0) */
    subq $56, %rdx
    leaq (%rax,%rcx,56), %r10   /* b = &Q(c,0) */
    movsd (%rdx), %xmm0         /* a[VELX] */
    movsd (%r10), %xmm1         /* b[VELX] */
    subsd %xmm1, %xmm0
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm0          /* d = max(a-b, 0) */
    mulsd -64(%rbp), %xmm0      /* nu = cvisc*d */

    /* cons(a, ua) */
    leaq -200(%rbp), %r11
    movq %rdx, %rdi
    movq %r11, %rsi
    call cons

    /* cons(b, ub) */
    leaq -240(%rbp), %r14
    movq %r10, %rdi
    movq %r14, %rsi
    call cons

    /* for v=0..4: F[v] += nu*(ua[v]-ub[v]) */
    movq -72(%rbp), %rax
    movq -80(%rbp), %rcx
    leaq (%rax,%rcx,40), %rcx
    leaq -200(%rbp), %rdx
    leaq -240(%rbp), %rsi
    movl $5, %r8d
.visc_loop:
    movsd (%rdx), %xmm1
    movsd (%rsi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rcx), %xmm1
    movsd %xmm1, (%rcx)
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rsi
    decl %r8d
    jnz .visc_loop

.skip_visc:

.skip_flux:
    /* for (v=0..6) prevp[v] = qp[v]; */
    movq %r13, %rsi
    movq %rbx, %rdi
    movl $7, %ecx
    rep movsq

    /* c++ */
    incq -80(%rbp)
    movq -80(%rbp), %rax
    cmpq -8(%rbp), %rax
    jle .loop_start

    leave
    ret

/* flattening: takes q, i, returns double */
flattening:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    movq %rdi, -8(%rbp)  /* q */
    movq %rsi, -16(%rbp) /* i */

    /* dp = Q(i+1,PRES) - Q(i-1,PRES) */
    leaq 7(%rsi), %rax
    leaq -7(%rsi), %rcx
    movq -8(%rbp), %rdx
    leaq (%rdx,%rax,8), %rax
    leaq (%rdx,%rcx,8), %rcx
    movsd 32(%rax), %xmm0   /* PRES offset 4*8=32 */
    movsd 32(%rcx), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)  /* dp */

    /* dp2 = Q(i+2,PRES) - Q(i-2,PRES) */
    leaq 14(%rsi), %rax
    leaq -14(%rsi), %rcx
    leaq (%rdx,%rax,8), %rax
    leaq (%rdx,%rcx,8), %rcx
    movsd 32(%rax), %xmm0
    movsd 32(%rcx), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)  /* dp2 */

    /* fabs(dp) */
    movsd -24(%rbp), %xmm0
    andpd .abs_mask(%rip), %xmm0
    movsd %xmm0, -24(%rbp)

    /* fabs(dp2) */
    movsd -32(%rbp), %xmm0
    andpd .abs_mask(%rip), %xmm0
    movsd %xmm0, -32(%rbp)

    /* b = dp / max(dp2, 1e-99) */
    movsd .tiny_1e99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, -40(%rbp)  /* b */

    /* z = dp / (Q(i,GAMC)*Q(i,PRES)) */
    movq -16(%rbp), %rax
    movq -8(%rbp), %rcx
    leaq (%rcx,%rax,8), %rdx
    movsd 40(%rdx), %xmm0   /* GAMC */
    mulsd 32(%rdx), %xmm0   /* PRES */
    movsd -24(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -48(%rbp)  /* z */

    /* a = (0.85 - b) / 0.10 */
    movsd .c_085(%rip), %xmm0
    subsd -40(%rbp), %xmm0
    divsd .c_010(%rip), %xmm0
    /* min(1.0) */
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    /* max(0.0) */
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)  /* a */

    /* if Q(i+1,VELX) < Q(i,VELX) */
    movq -16(%rbp), %rax
    addq $1, %rax
    leaq (%rcx,%rax,8), %rdx
    movsd 8(%rdx), %xmm0    /* VELX */
    leaq (%rcx,-8(%rbp), %rax)  /* wrong, fix with left */
    movq -16(%rbp), %rax
    leaq (%rcx,%rax,8), %rdx
    movsd 8(%rdx), %xmm1
    ucomisd %xmm1, %xmm0
    jae .skip_fz

    /* fz = (0.75 - z) / 0.50 */
    movsd .c_075(%rip), %xmm0
    subsd -48(%rbp), %xmm0
    divsd .c_050(%rip), %xmm0
    minsd .c_1(%rip), %xmm0
    /* f = max(a, fz) */
    maxsd -56(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)
    jmp .flatten_finish

.skip_fz:
    movsd -56(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)

.flatten_finish:
    minsd .c_1(%rip), %xmm0
    leave
    ret

/* reconstruct: q, i, f, smalldens, smallpres, qm, qp */
reconstruct:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    movq %rdi, -8(%rbp)   /* q */
    movq %rsi, -16(%rbp)  /* i */
    movsd %xmm0, -24(%rbp) /* f */
    movsd %xmm1, -32(%rbp) /* smalldens */
    movsd %xmm2, -40(%rbp) /* smallpres */
    movq %rcx, -48(%rbp)   /* qm */
    movq %r8, -56(%rbp)    /* qp */

    /* Loop v=0..6 */
    xorl %r9d, %r9d
.recon_loop:
    movq -16(%rbp), %rax
    leaq (%rax,%r9,1), %rcx   /* v offset */
    imulq $7, %rax, %rdx
    addq %r9, %rdx
    movq -8(%rbp), %rsi
    /* s0..s4 */
    leaq -14(%rdx), %r10
    leaq -7(%rdx), %r11
    leaq (%rdx), %r12
    leaq 7(%rdx), %r13
    leaq 14(%rdx), %r14
    movsd (%rsi,%r10,8), %xmm0  /* s0 */
    movsd %xmm0, -64(%rbp)
    movsd (%rsi,%r11,8), %xmm0
    movsd %xmm0, -72(%rbp)
    movsd (%rsi,%r12,8), %xmm0
    movsd %xmm0, -80(%rbp)
    movsd (%rsi,%r13,8), %xmm0
    movsd %xmm0, -88(%rbp)
    movsd (%rsi,%r14,8), %xmm0
    movsd %xmm0, -96(%rbp)

    /* Compute cp1..cp3, cm1..cm3 */
    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd -64(%rbp), %xmm0
    mulsd .c_2(%rip), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd .c_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd .c_11(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .c_6(%rip), %xmm0
    movsd %xmm0, -104(%rbp)

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd -72(%rbp), %xmm0
    negsd %xmm0
    movsd -80(%rbp), %xmm1
    mulsd .c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd .c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .c_6(%rip), %xmm0
    movsd %xmm0, -112(%rbp)

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd -80(%rbp), %xmm0
    mulsd .c_2(%rip), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd .c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd .c_6(%rip), %xmm0
    movsd %xmm0, -120(%rbp)

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd -64(%rbp), %xmm0
    negsd %xmm0
    movsd -72(%rbp), %xmm1
    mulsd .c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd .c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .c_6(%rip), %xmm0
    movsd %xmm0, -128(%rbp)

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd -72(%rbp), %xmm0
    mulsd .c_2(%rip), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd .c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd .c_6(%rip), %xmm0
    movsd %xmm0, -136(%rbp)

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd -80(%rbp), %xmm0
    mulsd .c_11(%rip), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd .c_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd .c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd .c_6(%rip), %xmm0
    movsd %xmm0, -144(%rbp)

    /* Compute b1,b2,b3 */
    /* b1: t = s0-2*s1+s2 ; u = s0-4*s1+3*s2 */
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    movsd %xmm0, %xmm3
    mulsd .c_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -152(%rbp)  /* t */
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd .c_4(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd .c_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)  /* u */
    /* b1 = 13/12*t*t + 0.25*u*u */
    movsd -152(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .c_1312(%rip), %xmm0
    movsd -160(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .c_025(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)  /* b1 */

    /* b2 */
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movaps %xmm0, %xmm3
    mulsd .c_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -152(%rbp)
    /* u = s1 - s3 */
    movsd -72(%rbp), %xmm0
    subsd -88(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -152(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .c_1312(%rip), %xmm0
    movsd -160(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .c_025(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)  /* b2 */

    /* b3 */
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    movaps %xmm0, %xmm3
    mulsd .c_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, -152(%rbp)
    /* u = 3*s2 - 4*s3 + s4 */
    movsd -80(%rbp), %xmm0
    mulsd .c_3(%rip), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd .c_4(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd -96(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -152(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .c_1312(%rip), %xmm0
    movsd -160(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .c_025(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)  /* b3 */

    /* tau = |b1-b3| */
    movsd -168(%rbp), %xmm0
    subsd -184(%rbp), %xmm0
    andpd .abs_mask(%rip), %xmm0
    movsd %xmm0, -192(%rbp)

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd -168(%rbp), %xmm1
    addsd .tiny_1e36(%rip), %xmm1
    movsd -192(%rbp), %xmm0
    divsd %xmm1, %xmm0
    addsd .c_1(%rip), %xmm0
    movsd %xmm0, -168(%rbp)

    /* b2 = 1 + tau/(b2+1e-36) */
    movsd -176(%rbp), %xmm1
    addsd .tiny_1e36(%rip), %xmm1
    movsd -192(%rbp), %xmm0
    divsd %xmm1, %xmm0
    addsd .c_1(%rip), %xmm0
    movsd %xmm0, -176(%rbp)

    /* b3 = 1 + tau/(b3+1e-36) */
    movsd -184(%rbp), %xmm1
    addsd .tiny_1e36(%rip), %xmm1
    movsd -192(%rbp), %xmm0
    divsd %xmm1, %xmm0
    addsd .c_1(%rip), %xmm0
    movsd %xmm0, -184(%rbp)

    /* up = (0.1*b1*cp1 + 0.6*b2*cp2 + 0.3*b3*cp3) / (w1+w2+w3) */
    movsd -168(%rbp), %xmm0
    mulsd .c_01(%rip), %xmm0
    mulsd -104(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd .c_06(%rip), %xmm1
    mulsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd .c_03(%rip), %xmm1
    mulsd -120(%rbp), %xmm1
    addsd %xmm1, %xmm0
    /* denominator */
    movsd -168(%rbp), %xmm1
    mulsd .c_01(%rip), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd .c_06(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd -184(%rbp), %xmm2
    mulsd .c_03(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)  /* up */

    /* um = (0.3*b1*cm1 + 0.6*b2*cm2 + 0.1*b3*cm3) / (w1+w2+w3) */
    movsd -168(%rbp), %xmm0
    mulsd .c_03(%rip), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd .c_06(%rip), %xmm1
    mulsd -136(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd .c_01(%rip), %xmm1
    mulsd -144(%rbp), %xmm1
    addsd %xmm1, %xmm0
    /* denominator */
    movsd -168(%rbp), %xmm1
    mulsd .c_03(%rip), %xmm1
    movsd -176(%rbp), %xmm2
    mulsd .c_06(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd -184(%rbp), %xmm2
    mulsd .c_01(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)  /* um */

    /* blend with f */
    movsd -24(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd .c_1(%rip), %xmm2
    subsd %xmm0, %xmm2
    mulsd -80(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp) /* up */

    movsd -24(%rbp), %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd .c_1(%rip), %xmm2
    subsd %xmm0, %xmm2
    mulsd -80(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -208(%rbp) /* um */

    /* if ((up-s2)*(s2-um) <= 0) um = s2; up = s2; */
    movsd -200(%rbp), %xmm0
    subsd -80(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    subsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .recon_store
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    movsd %xmm0, -208(%rbp)

.recon_store:
    /* qm[v] = um ; qp[v] = up */
    movq -48(%rbp), %rax
    movq -56(%rbp), %rcx
    movsd -208(%rbp), %xmm0
    movsd %xmm0, (%rax,%r9,8)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%rcx,%r9,8)

    incq %r9
    cmpq $7, %r9
    jl .recon_loop

    /* dens and pres clamps */
    movq -48(%rbp), %rax
    movsd (%rax), %xmm0
    ucomisd -32(%rbp), %xmm0
    jae .skip_qm_dens
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.skip_qm_dens:
    movsd 32(%rax), %xmm0
    ucomisd -40(%rbp), %xmm0
    jae .skip_qm_pres
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.skip_qm_pres:

    movq -56(%rbp), %rax
    movsd (%rax), %xmm0
    ucomisd -32(%rbp), %xmm0
    jae .skip_qp_dens
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.skip_qp_dens:
    movsd 32(%rax), %xmm0
    ucomisd -40(%rbp), %xmm0
    jae .skip_qp_pres
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.skip_qp_pres:

    leave
    ret

/* cons: q, u */
cons:
    pushq %rbp
    movq %rsp, %rbp
    movq %rdi, -8(%rbp)  /* q */
    movq %rsi, -16(%rbp) /* u */
    movsd (%rdi), %xmm0  /* q[0] */
    movsd %xmm0, (%rsi)  /* u[0] */
    movsd (%rdi), %xmm0
    mulsd 8(%rdi), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd (%rdi), %xmm0
    mulsd 16(%rdi), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd (%rdi), %xmm0
    mulsd 24(%rdi), %xmm0
    movsd %xmm0, 24(%rsi)
    /* u[4] = 0.5*rho*(vx^2+vy^2+vz^2) + q[6] */
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%rdi), %xmm0
    mulsd .c_05(%rip), %xmm0
    addsd 48(%rdi), %xmm0
    movsd %xmm0, 32(%rsi)
    leave
    ret

/* phys: q, u, f */
phys:
    pushq %rbp
    movq %rsp, %rbp
    movq %rdi, -8(%rbp)  /* q */
    movq %rsi, -16(%rbp) /* u */
    movq %rdx, -24(%rbp) /* f */
    movsd 8(%rdi), %xmm0 /* un */
    /* f[0..4] = u[v]*un */
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    movsd 8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdx)
    movsd 16(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdx)
    movsd 24(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdx)
    /* f[1] += q[4] */
    movsd 8(%rdx), %xmm1
    addsd 32(%rdi), %xmm1
    movsd %xmm1, 8(%rdx)
    /* f[4] = (u[4]+q[4])*un */
    movsd 32(%rsi), %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)
    leave
    ret

/* star: q, u, bound, contact, pstar, us */
star:
    pushq %rbp
    movq %rsp, %rbp
    movsd %xmm0, -8(%rbp)  /* bound */
    movsd %xmm1, -16(%rbp) /* contact */
    movsd %xmm2, -24(%rbp) /* pstar */
    movq %r8, -32(%rbp)    /* us */
    /* numer = bound - q[VELX] */
    movsd -8(%rbp), %xmm0
    subsd 8(%rdi), %xmm0
    movsd %xmm0, -40(%rbp)
    /* denom = bound - contact */
    movsd -8(%rbp), %xmm0
    subsd -16(%rbp), %xmm0
    movsd %xmm0, -48(%rbp)
    /* us[0] = q[0]*numer/denom */
    movsd (%rdi), %xmm0
    mulsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, (%r8)
    /* us[2] = u[2]*numer/denom */
    movsd 16(%rsi), %xmm0
    mulsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    /* us[3] = u[3]*numer/denom */
    movsd 24(%rsi), %xmm0
    mulsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    /* us[1] = us[0]*contact */
    movsd (%r8), %xmm0
    mulsd -16(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    /* us[4] = (u[4]*numer + pstar*contact - q[PRES]*un)/denom */
    movsd 32(%rsi), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -16(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    mulsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    leave
    ret

/* riemann: L, R, hll, tiny, F */
riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $192, %rsp
    movq %rdi, -8(%rbp)   /* L */
    movq %rsi, -16(%rbp)  /* R */
    movl %edx, -20(%rbp)  /* hll */
    movsd %xmm0, -32(%rbp) /* tiny */
    movq %r9, -40(%rbp)   /* F */

    /* m = min(L[0],R[0],L[4],R[4]) */
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp) /* m */

    /* if (m < tiny) zero F return */
    ucomisd -32(%rbp), %xmm0
    jae .not_tiny
    movq -40(%rbp), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    leave
    ret

.not_tiny:
    /* al = sqrt(L[5]*L[4]/L[0]) */
    movsd 40(%rdi), %xmm0  /* L[5] */
    mulsd 32(%rdi), %xmm0  /* L[4] */
    divsd (%rdi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -56(%rbp) /* al */
    /* ar = sqrt(R[5]*R[4]/R[0]) */
    movsd 40(%rsi), %xmm0
    mulsd 32(%rsi), %xmm0
    divsd (%rsi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -64(%rbp) /* ar */
    /* sl = min(L[1]-al, R[1]-ar) */
    movsd 8(%rdi), %xmm0
    subsd -56(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    subsd -64(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp) /* sl */
    /* sr = max(L[1]+al, R[1]+ar) */
    movsd 8(%rdi), %xmm0
    addsd -56(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    addsd -64(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp) /* sr */

    /* cons(L, ul) ; cons(R, ur) */
    leaq -136(%rbp), %rcx
    movq %rdi, %rsi
    movq %rcx, %rdi
    call cons
    leaq -168(%rbp), %rcx
    movq -16(%rbp), %rsi
    movq %rcx, %rdi
    call cons

    /* phys(L, ul, fl) */
    leaq -200(%rbp), %rcx
    leaq -136(%rbp), %rdx
    movq -8(%rbp), %rdi
    movq %rdx, %rsi
    movq %rcx, %rdx
    call phys
    /* phys(R, ur, fr) */
    leaq -232(%rbp), %rcx
    leaq -168(%rbp), %rdx
    movq -16(%rbp), %rdi
    movq %rdx, %rsi
    movq %rcx, %rdx
    call phys

    /* if hll */
    cmpl $0, -20(%rbp)
    je .not_hll

    /* hll path */
    movsd -72(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .hll_sl_gt0
    movsd -80(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .hll_sr_lt0
    /* else middle */
    movq -40(%rbp), %rax
    movq -200(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movq -232(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movq -136(%rbp), %xmm1
    subsd -168(%rbp), %xmm1
    mulsd -80(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    subsd -72(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    /* repeat for 5 */
    movsd 8(%rax), %xmm0
    movsd -200+8(%rbp), %xmm2
    mulsd -80(%rbp), %xmm2
    movsd -232+8(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136+8(%rbp), %xmm3
    subsd -168+8(%rbp), %xmm3
    mulsd -80(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)
    /* etc for 2,3,4 */
    movsd 16(%rax), %xmm0
    movsd -200+16(%rbp), %xmm2
    mulsd -80(%rbp), %xmm2
    movsd -232+16(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136+16(%rbp), %xmm3
    subsd -168+16(%rbp), %xmm3
    mulsd -80(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 16(%rax)
    movsd 24(%rax), %xmm0
    movsd -200+24(%rbp), %xmm2
    mulsd -80(%rbp), %xmm2
    movsd -232+24(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136+24(%rbp), %xmm3
    subsd -168+24(%rbp), %xmm3
    mulsd -80(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 24(%rax)
    movsd 32(%rax), %xmm0
    movsd -200+32(%rbp), %xmm2
    mulsd -80(%rbp), %xmm2
    movsd -232+32(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136+32(%rbp), %xmm3
    subsd -168+32(%rbp), %xmm3
    mulsd -80(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 32(%rax)
    leave
    ret

.hll_sl_gt0:
    /* copy fl to F */
    movq -40(%rbp), %rax
    movq -200(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movq -200+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movq -200+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movq -200+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movq -200+32(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.hll_sr_lt0:
    /* copy fr to F */
    movq -40(%rbp), %rax
    movq -232(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movq -232+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movq -232+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movq -232+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movq -232+32(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.not_hll:
    /* non-HLL */
    movsd -72(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .nonhll_sl_ge0
    movsd -80(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .nonhll_sr_lt0
    /* else middle */
    /* lm = L[0]*(sl-L[1]) */
    movsd (%rdi), %xmm0
    movsd -72(%rbp), %xmm1
    subsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)  /* careful reuse */
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)
    /* rm = R[0]*(sr-R[1]) */
    movsd (%rsi), %xmm0
    movsd -80(%rbp), %xmm1  /* this is sr */
    subsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    /* contact = (rm*R[1] - lm*L[1] + L[4] - R[4]) / (rm - lm) */
    movsd -96(%rbp), %xmm0
    mulsd 8(%rsi), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    subsd -88(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp) /* contact */
    /* pstar = lm*(contact-L[1]) + L[4] */
    movsd -88(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    subsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rdi), %xmm0
    movsd %xmm0, -112(%rbp) /* pstar */

    /* if contact >= 0 */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, -104(%rbp)
    jb .star_right
    /* star(L, ul, sl, contact, pstar, us) */
    leaq -144(%rbp), %rcx
    movq -8(%rbp), %rdi
    leaq -136(%rbp), %rsi
    movsd -72(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movq %rcx, %r8
    call star
    /* F = fl + sl*(us-ul) */
    movq -40(%rbp), %rax
    movq -200(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    subsd -136(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax)
    /* repeat for 2,3,4 */
    movq -200+8(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+8(%rbp), %xmm2
    subsd -136+8(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rax)
    movq -200+16(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+16(%rbp), %xmm2
    subsd -136+16(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rax)
    movq -200+24(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+24(%rbp), %xmm2
    subsd -136+24(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rax)
    movq -200+32(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+32(%rbp), %xmm2
    subsd -136+32(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.star_right:
    /* star(R, ur, sr, contact, pstar, us) */
    leaq -144(%rbp), %rcx
    movq -16(%rbp), %rdi
    leaq -168(%rbp), %rsi
    movsd -80(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movq %rcx, %r8
    call star
    /* F = fr + sr*(us-ur) */
    movq -40(%rbp), %rax
    movq -232(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    subsd -168(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax)
    /* repeat for rest */
    movq -232+8(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+8(%rbp), %xmm2
    subsd -168+8(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rax)
    movq -232+16(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+16(%rbp), %xmm2
    subsd -168+16(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rax)
    movq -232+24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+24(%rbp), %xmm2
    subsd -168+24(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rax)
    movq -232+32(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+32(%rbp), %xmm2
    subsd -168+32(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.nonhll_sl_ge0:
    /* copy fl */
    movq -40(%rbp), %rax
    movq -200(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movq -200+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movq -200+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movq -200+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movq -200+32(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.nonhll_sr_lt0:
    /* copy fr */
    movq -40(%rbp), %rax
    movq -232(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movq -232+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movq -232+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movq -232+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movq -232+32(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.section .rodata
.align 16
.abs_mask:  .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.tiny_1e99: .double 1e-99
.tiny_1e36: .double 1e-36
.c_1:       .double 1.0
.c_0:       .double 0.0
.c_085:     .double 0.85
.c_075:     .double 0.75
.c_010:     .double 0.10
.c_050:     .double 0.50
.c_2:       .double 2.0
.c_3:       .double 3.0
.c_4:       .double 4.0
.c_5:       .double 5.0
.c_6:       .double 6.0
.c_7:       .double 7.0
.c_11:      .double 11.0
.c_1312:    .double 13.0/12.0
.c_025:     .double 0.25
.c_05:      .double 0.5
.c_01:      .double 0.1
.c_03:      .double 0.3
.c_06:      .double 0.6
