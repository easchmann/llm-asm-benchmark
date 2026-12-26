.globl ni_faceflux

.text

/* Constants */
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
   r8  = tiny (xmm0)
   r9  = smalldens (xmm1)
   stack: smallpres (xmm2), cvisc, flux
*/

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $288, %rsp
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

    /* Local arrays: prevp[7] at rbp-144, qm[7] at rbp-200, qp[7] at rbp-256 */
    leaq -144(%rbp), %rbx   /* prevp */
    leaq -200(%rbp), %r12   /* qm */
    leaq -256(%rbp), %r13   /* qp */

    /* Loop initialization: c = -1 */
    movq $-1, -80(%rbp)

.loop_start:
    /* flattening(q, c) */
    movq -16(%rbp), %rdi
    movq -80(%rbp), %rsi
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

    /* compute hll = hybrid && (shock[c] || shock[c+1]) */
    movl -28(%rbp), %eax
    testl %eax, %eax
    je .hll_false
    movq -24(%rbp), %rax
    movq -80(%rbp), %rcx
    leaq (%rax,%rcx,8), %rdx
    movq 0(%rdx), %rsi
    movq 8(%rdx), %rdi
    orq %rdi, %rsi
    testq %rsi, %rsi
    jne .hll_true
.hll_false:
    xorl %edx, %edx
    jmp .hll_done
.hll_true:
    movl $1, %edx
.hll_done:
    movl %edx, %ecx

    /* riemann(prevp, qm, hll, tiny, F) */
    movq %rbx, %rdi
    movq %r12, %rsi
    movsd -40(%rbp), %xmm0
    movq -72(%rbp), %r8
    movq -80(%rbp), %rax
    imulq $5, %rax, %rax
    imulq $8, %rax, %rax
    addq %rax, %r8
    movq %r8, %r9
    call riemann

    /* if (cvisc != 0.0) */
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_visc

    /* compute a = &Q(c-1,0), b = &Q(c,0) */
    movq -16(%rbp), %rax
    movq -80(%rbp), %rcx
    imulq $7, %rcx, %rdx
    imulq $8, %rdx, %rdx
    leaq (%rax,%rdx), %r10   /* base for Q(c,0) */
    subq $56, %r10           /* a = Q(c-1,0) */
    movq %r10, -96(%rbp)
    movq -16(%rbp), %rax
    movq -80(%rbp), %rcx
    imulq $7, %rcx, %rdx
    imulq $8, %rdx, %rdx
    leaq (%rax,%rdx), %r10   /* b = Q(c,0) */
    movq %r10, -104(%rbp)

    /* d = max(a[VELX] - b[VELX], 0) */
    movq -96(%rbp), %rax
    movsd 8(%rax), %xmm0
    movq -104(%rbp), %rax
    movsd 8(%rax), %xmm1
    subsd %xmm1, %xmm0
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd -64(%rbp), %xmm0
    movsd %xmm0, -112(%rbp)  /* nu */

    /* cons(a, ua) */
    movq -96(%rbp), %rdi
    leaq -136(%rbp), %rsi
    call cons

    /* cons(b, ub) */
    movq -104(%rbp), %rdi
    leaq -168(%rbp), %rsi
    call cons

    /* F[c][v] += nu * (ua[v] - ub[v]) for v=0..4 */
    movq -72(%rbp), %rax
    movq -80(%rbp), %rcx
    imulq $5, %rcx, %rcx
    imulq $8, %rcx, %rcx
    addq %rcx, %rax
    movq -112(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    movl $0, -180(%rbp)
.visc_loop:
    movl -180(%rbp), %ecx
    leaq -136(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm1
    leaq -168(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
    movsd -176(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    movsd (%rax,%rcx,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax,%rcx,8)
    incl -180(%rbp)
    cmpl $5, -180(%rbp)
    jl .visc_loop

.skip_visc:

.skip_flux:
    /* copy qp to prevp: 7 doubles */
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

/* flattening: q in rdi, i in rsi; returns double in xmm0 */
flattening:
    pushq %rbp
    movq %rsp, %rbp
    subq $64, %rsp
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)

    /* dp = Q(i+1,PRES) - Q(i-1,PRES) */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    leaq 7(%rcx), %rdx
    leaq -7(%rcx), %rsi
    imulq $8, %rdx, %rdx
    imulq $8, %rsi, %rsi
    movsd (%rax,%rdx), %xmm0
    addq $32, %rdx
    movsd (%rax,%rdx), %xmm2
    movsd %xmm2, -24(%rbp)
    movsd (%rax,%rsi), %xmm0
    addq $32, %rsi
    movsd (%rax,%rsi), %xmm1
    movsd -24(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)   /* dp */

    /* dp2 = Q(i+2,PRES) - Q(i-2,PRES) */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    leaq 14(%rcx), %rdx
    leaq -14(%rcx), %rsi
    imulq $8, %rdx, %rdx
    imulq $8, %rsi, %rsi
    movsd (%rax,%rdx), %xmm0
    addq $32, %rdx
    movsd (%rax,%rdx), %xmm2
    movsd %xmm2, -40(%rbp)
    movsd (%rax,%rsi), %xmm0
    addq $32, %rsi
    movsd (%rax,%rsi), %xmm1
    movsd -40(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)   /* dp2 */

    /* abs(dp) */
    movsd -32(%rbp), %xmm0
    andpd .abs_mask(%rip), %xmm0
    movsd %xmm0, -32(%rbp)

    /* abs(dp2) */
    movsd -40(%rbp), %xmm0
    andpd .abs_mask(%rip), %xmm0
    movsd %xmm0, -40(%rbp)

    /* b = dp / max(dp2, 1e-99) */
    movsd .tiny_1e99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, -48(%rbp)   /* b */

    /* z = dp / (Q(i,GAMC)*Q(i,PRES)) */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq $7, %rcx, %rcx
    imulq $8, %rcx, %rcx
    leaq (%rax,%rcx), %rdx
    movsd 40(%rdx), %xmm0
    mulsd 32(%rdx), %xmm0
    movsd -32(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -56(%rbp)   /* z */

    /* a = min(max((0.85-b)/0.10, 0), 1) */
    movsd .c_085(%rip), %xmm0
    subsd -48(%rbp), %xmm0
    divsd .c_010(%rip), %xmm0
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   /* a */

    /* if Q(i+1,VELX) < Q(i,VELX) */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    leaq 1(%rcx), %rdx
    imulq $7, %rdx, %rdx
    imulq $8, %rdx, %rdx
    movsd 8(%rax,%rdx), %xmm0
    movq -16(%rbp), %rcx
    imulq $7, %rcx, %rcx
    imulq $8, %rcx, %rcx
    movsd 8(%rax,%rcx), %xmm1
    ucomisd %xmm1, %xmm0
    jae .skip_fz

    /* fz = min(max((0.75-z)/0.50, 0), 1) */
    movsd .c_075(%rip), %xmm0
    subsd -56(%rbp), %xmm0
    divsd .c_050(%rip), %xmm0
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    /* f = max(a, fz) */
    maxsd -64(%rbp), %xmm0
    jmp .flatten_finish

.skip_fz:
    movsd -64(%rbp), %xmm0
.flatten_finish:
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    leave
    ret

/* reconstruct: q(rdi), i(rsi), f(xmm0), smalldens(xmm1), smallpres(xmm2), qm(rcx), qp(r8) */
reconstruct:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movsd %xmm0, -24(%rbp)
    movsd %xmm1, -32(%rbp)
    movsd %xmm2, -40(%rbp)
    movq %rcx, -48(%rbp)
    movq %r8, -56(%rbp)

    xorl %r9d, %r9d   /* v */
.recon_loop:
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq $7, %rcx, %rdx
    addq %r9, %rdx
    imulq $8, %rdx, %rdx
    leaq (%rax,%rdx), %r10   /* base */

    /* s0..s4 */
    movsd -56(%r10), %xmm0
    movsd %xmm0, -64(%rbp)
    movsd -48(%r10), %xmm0
    movsd %xmm0, -72(%rbp)
    movsd -40(%r10), %xmm0
    movsd %xmm0, -80(%rbp)
    movsd -32(%r10), %xmm0
    movsd %xmm0, -88(%rbp)
    movsd -24(%r10), %xmm0
    movsd %xmm0, -96(%rbp)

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
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd -80(%rbp), %xmm0
    mulsd .c_5(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd -88(%rbp), %xmm0
    mulsd .c_2(%rip), %xmm0
    addsd %xmm0, %xmm1
    divsd .c_6(%rip), %xmm1
    movsd %xmm1, -112(%rbp)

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
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm0
    mulsd .c_5(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd -80(%rbp), %xmm0
    mulsd .c_2(%rip), %xmm0
    addsd %xmm0, %xmm1
    divsd .c_6(%rip), %xmm1
    movsd %xmm1, -128(%rbp)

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

    /* compute b1,b2,b3 */
    /* b1: t = s0-2*s1+s2; u = s0-4*s1+3*s2 */
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd .c_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd -80(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)  /* t */
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd .c_4(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd .c_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)  /* u */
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
    mulsd .c_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd -88(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)  /* t */
    movsd -72(%rbp), %xmm0
    subsd -88(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)  /* u */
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
    mulsd .c_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd -96(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)  /* t */
    movsd -80(%rbp), %xmm0
    mulsd .c_3(%rip), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd .c_4(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd -96(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)  /* u */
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

    /* up = (0.1*b1*cp1 + 0.6*b2*cp2 + 0.3*b3*cp3) / (0.1*b1+0.6*b2+0.3*b3) */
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

    /* um = (0.3*b1*cm1 + 0.6*b2*cm2 + 0.1*b3*cm3) / (0.3*b1+0.6*b2+0.1*b3) */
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

    /* blend with f: up = f*up + (1-f)*s2 */
    movsd -24(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd .c_1(%rip), %xmm2
    subsd %xmm0, %xmm2
    mulsd -80(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp)

    /* um = f*um + (1-f)*s2 */
    movsd -24(%rbp), %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd .c_1(%rip), %xmm2
    subsd %xmm0, %xmm2
    mulsd -80(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -208(%rbp)

    /* check: (up-s2)*(s2-um) <= 0 */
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
    movq -48(%rbp), %rax
    movsd -208(%rbp), %xmm0
    movsd %xmm0, (%rax,%r9,8)
    movq -56(%rbp), %rax
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%rax,%r9,8)

    incq %r9
    cmpq $7, %r9
    jl .recon_loop

    /* clamps */
    movq -48(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .skip_qm_dens
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.skip_qm_dens:
    movsd 32(%rax), %xmm0
    movsd -40(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .skip_qm_pres
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.skip_qm_pres:

    movq -56(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .skip_qp_dens
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.skip_qp_dens:
    movsd 32(%rax), %xmm0
    movsd -40(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .skip_qp_pres
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.skip_qp_pres:

    leave
    ret

/* cons: q(rdi), u(rsi) */
cons:
    pushq %rbp
    movq %rsp, %rbp
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    movsd (%rdi), %xmm0
    mulsd 8(%rdi), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd (%rdi), %xmm0
    mulsd 16(%rdi), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd (%rdi), %xmm0
    mulsd 24(%rdi), %xmm0
    movsd %xmm0, 24(%rsi)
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

/* phys: q(rdi), u(rsi), f(rdx) */
phys:
    pushq %rbp
    movq %rsp, %rbp
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movsd 8(%rdi), %xmm0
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
    movsd 8(%rdx), %xmm1
    addsd 32(%rdi), %xmm1
    movsd %xmm1, 8(%rdx)
    movsd 32(%rsi), %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)
    leave
    ret

/* star: q(rdi), u(rsi), bound(xmm0), contact(xmm1), pstar(xmm2), us(r8) */
star:
    pushq %rbp
    movq %rsp, %rbp
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movq %r8, -32(%rbp)
    movsd -8(%rbp), %xmm0
    subsd 8(%rdi), %xmm0
    movsd %xmm0, -40(%rbp)
    movsd -8(%rbp), %xmm0
    subsd -16(%rbp), %xmm0
    movsd %xmm0, -48(%rbp)
    movsd (%rdi), %xmm0
    mulsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd 16(%rsi), %xmm0
    mulsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd 24(%rsi), %xmm0
    mulsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd (%r8), %xmm0
    mulsd -16(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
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

/* riemann: L(rdi), R(rsi), hll(edx), tiny(xmm0), F(r9) */
riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movl %edx, -20(%rbp)
    movsd %xmm0, -32(%rbp)
    movq %r9, -40(%rbp)

    /* m = min(L[0],R[0],L[4],R[4]) */
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)

    /* if (m < tiny) zero F and return */
    movsd -48(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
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
    movsd 40(%rdi), %xmm0
    mulsd 32(%rdi), %xmm0
    divsd (%rdi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -56(%rbp)

    /* ar = sqrt(R[5]*R[4]/R[0]) */
    movsd 40(%rsi), %xmm0
    mulsd 32(%rsi), %xmm0
    divsd (%rsi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -64(%rbp)

    /* sl = min(L[1]-al, R[1]-ar) */
    movsd 8(%rdi), %xmm0
    subsd -56(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    subsd -64(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)

    /* sr = max(L[1]+al, R[1]+ar) */
    movsd 8(%rdi), %xmm0
    addsd -56(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    addsd -64(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)

    /* cons(L, ul) at rbp-136 */
    movq -8(%rbp), %rdi
    leaq -136(%rbp), %rsi
    call cons

    /* cons(R, ur) at rbp-168 */
    movq -16(%rbp), %rdi
    leaq -168(%rbp), %rsi
    call cons

    /* phys(L, ul, fl) at rbp-200 */
    movq -8(%rbp), %rdi
    leaq -136(%rbp), %rsi
    leaq -200(%rbp), %rdx
    call phys

    /* phys(R, ur, fr) at rbp-232 */
    movq -16(%rbp), %rdi
    leaq -168(%rbp), %rsi
    leaq -232(%rbp), %rdx
    call phys

    /* if hll */
    cmpl $0, -20(%rbp)
    je .not_hll

    /* HLL path */
    movsd -72(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .hll_sl_gt0
    movsd -80(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .hll_sr_lt0

    /* middle: F = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl) */
    movq -40(%rbp), %rax
    movsd -80(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -232(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -168(%rbp), %xmm3
    subsd -136(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd -80(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    movsd -80(%rbp), %xmm0
    movsd -200+8(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -232+8(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -168+8(%rbp), %xmm3
    subsd -136+8(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd -80(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%rax)

    movsd -80(%rbp), %xmm0
    movsd -200+16(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -232+16(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -168+16(%rbp), %xmm3
    subsd -136+16(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd -80(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%rax)

    movsd -80(%rbp), %xmm0
    movsd -200+24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -232+24(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -168+24(%rbp), %xmm3
    subsd -136+24(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd -80(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%rax)

    movsd -80(%rbp), %xmm0
    movsd -200+32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -232+32(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -168+32(%rbp), %xmm3
    subsd -136+32(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd -80(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 32(%rax)
    leave
    ret

.hll_sl_gt0:
    movq -40(%rbp), %rax
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -200+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -200+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -200+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -200+32(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.hll_sr_lt0:
    movq -40(%rbp), %rax
    movsd -232(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -232+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -232+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -232+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -232+32(%rbp), %xmm0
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
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .nonhll_sr_lt0

    /* lm = L[0]*(sl-L[1]) */
    movsd (%rdi), %xmm0
    movsd -72(%rbp), %xmm1
    subsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)

    /* rm = R[0]*(sr-R[1]) */
    movsd (%rsi), %xmm0
    movsd -80(%rbp), %xmm1
    subsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)

    /* contact = (rm*R[1] - lm*L[1] + L[4] - R[4]) / (rm-lm) */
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
    movsd %xmm0, -104(%rbp)  /* contact */

    /* pstar = lm*(contact-L[1]) + L[4] */
    movsd -88(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    subsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rdi), %xmm0
    movsd %xmm0, -112(%rbp)  /* pstar */

    /* if contact >= 0 */
    movsd -104(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .star_right

    /* star(L, ul, sl, contact, pstar, us) */
    movq -8(%rbp), %rdi
    leaq -136(%rbp), %rsi
    movsd -72(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    leaq -144(%rbp), %r8
    call star

    /* F = fl + sl*(us-ul) */
    movq -40(%rbp), %rax
    movsd -200(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    subsd -136(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax)
    movsd -200+8(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+8(%rbp), %xmm2
    subsd -136+8(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rax)
    movsd -200+16(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+16(%rbp), %xmm2
    subsd -136+16(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rax)
    movsd -200+24(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -144+24(%rbp), %xmm2
    subsd -136+24(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rax)
    movsd -200+32(%rbp), %xmm0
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
    movq -16(%rbp), %rdi
    leaq -168(%rbp), %rsi
    movsd -80(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    leaq -144(%rbp), %r8
    call star

    /* F = fr + sr*(us-ur) */
    movq -40(%rbp), %rax
    movsd -232(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    subsd -168(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax)
    movsd -232+8(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+8(%rbp), %xmm2
    subsd -168+8(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rax)
    movsd -232+16(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+16(%rbp), %xmm2
    subsd -168+16(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rax)
    movsd -232+24(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+24(%rbp), %xmm2
    subsd -168+24(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rax)
    movsd -232+32(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -144+32(%rbp), %xmm2
    subsd -168+32(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.nonhll_sl_ge0:
    movq -40(%rbp), %rax
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -200+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -200+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -200+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -200+32(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    leave
    ret

.nonhll_sr_lt0:
    movq -40(%rbp), %rax
    movsd -232(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -232+8(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -232+16(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -232+24(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -232+32(%rbp), %xmm0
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
.c_1312:    .double 1.0833333333333333  /* 13/12 */
.c_025:     .double 0.25
.c_05:      .double 0.5
.c_01:      .double 0.1
.c_03:      .double 0.3
.c_06:      .double 0.6
