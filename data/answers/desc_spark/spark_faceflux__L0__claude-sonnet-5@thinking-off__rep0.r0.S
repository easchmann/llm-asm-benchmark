/* spark_faceflux: x86-64 SysV, AT&T syntax, GAS */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/* Stack layout for local vars (all relative to rbp after push):
   We keep most state on the stack to avoid register pressure issues
   since we call no functions but use many scalar doubles.
*/

.equ Q_DENS, 0
.equ Q_VELX, 8
.equ Q_VELY, 16
.equ Q_VELZ, 24
.equ Q_PRES, 32
.equ Q_GAMC, 40
.equ Q_RHOE, 48
.equ QSZ, 56

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $512, %rsp
    /* save arguments into stack slots for safety across the loop */
    /* args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
             xmm2=smallpres, xmm3=cvisc, r8... wait flux is 9th arg -> stack */
    /* SysV: integer args in rdi,rsi,rdx,rcx,r8,r9; float args in xmm0..xmm7
       Here: n(rdi), q(rsi), shock(rdx), hybrid(rcx) are integer args 1-4.
       tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3) are float args.
       flux is integer arg 5 -> r8 */
    movq    %rdi, -8(%rsp)      /* n */
    movq    %rsi, -16(%rsp)     /* q */
    movq    %rdx, -24(%rsp)     /* shock */
    movq    %rcx, -32(%rsp)     /* hybrid */
    movq    %r8,  -40(%rsp)     /* flux */
    movsd   %xmm0, -48(%rsp)    /* tiny */
    movsd   %xmm1, -56(%rsp)    /* smalldens */
    movsd   %xmm2, -64(%rsp)    /* smallpres */
    movsd   %xmm3, -72(%rsp)    /* cvisc */

    /* prevp[7] at -160.. , qm[7] at -232.., qp[7] at -304.. */
    /* reserve: prevp: -72-56=-128 .. use offsets below */

    /* loop variable c from -1 to n */
    movq    $-1, -80(%rsp)      /* c */

faceflux_loop:
    movq    -80(%rsp), %rax
    cmpq    -8(%rsp), %rax
    jg      faceflux_done

    /* ---- compute flattening(q, c) into xmm_f, result stored at -88(%rsp) ---- */
    call_flattening:
    movq    -80(%rsp), %r12     /* c */
    movsd   .Lone(%rip), %xmm15 /* m = 1.0 */
    movq    $-1, %r13           /* ii = c-1 */
    addq    %r12, %r13
flat_loop:
    movq    %r13, %rax
    cmpq    %r12, %rax
    jg      flat_loop_end
    /* compute addresses: Q(ii,v) = q + 7*(ii+4+v_index)*8 ... but need per-cell base */
    movq    -16(%rsp), %rbx     /* q */
    /* base(ii) = q + (ii+4)*56 */
    leaq    4(%r13), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r14          /* r14 = &Q(ii,0) */

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movsd   56+Q_PRES(%r14), %xmm0   /* Q(ii+1,PRES): base+56 bytes per cell */
    movsd   -56+Q_PRES(%r14), %xmm1  /* Q(ii-1,PRES) */
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2   /* dp */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movsd   112+Q_PRES(%r14), %xmm0
    movsd   -112+Q_PRES(%r14), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm3  /* dp2 */

    /* ad = |dp| */
    movsd   %xmm2, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    /* ad2 = |dp2| */
    movsd   %xmm3, %xmm5
    andpd   .Labsmask(%rip), %xmm5

    /* beta = ad / max(ad2, 1e-99) */
    movsd   .Leps99(%rip), %xmm6
    maxsd   %xmm5, %xmm6   /* max(ad2,1e-99) -- careful operand order: maxsd dst,src => dst=max(dst,src) */
    /* maxsd %xmm5,%xmm6 computed max(xmm6,xmm5) into xmm6: that's max(1e-99, ad2) - correct, order doesn't matter for max of two finite positive numbers */
    movsd   %xmm4, %xmm7
    divsd   %xmm6, %xmm7   /* beta = ad/den */

    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    movsd   Q_GAMC(%r14), %xmm8
    movsd   Q_PRES(%r14), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    divsd   %xmm8, %xmm9   /* z */

    /* f = (0.85 - beta)/(0.85-0.75) */
    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm7, %xmm10
    divsd   .Lc010(%rip), %xmm10  /* f */
    /* f = min(f,1.0) */
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm10
    /* f = max(f,0.0) */
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10

    /* compare Q(ii+1,VELX) < Q(ii-1,VELX) */
    movsd   56+Q_VELX(%r14), %xmm12
    movsd   -56+Q_VELX(%r14), %xmm13
    comisd  %xmm13, %xmm12
    jae     flat_else
    /* fz = (0.75 - z)/(0.75-0.25) */
    movsd   .Lc075(%rip), %xmm14
    subsd   %xmm9, %xmm14
    divsd   .Lc050(%rip), %xmm14
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm14
    /* f = max(f, fz) */
    maxsd   %xmm14, %xmm10
    jmp     flat_endif
flat_else:
    movsd   .Lone(%rip), %xmm10
flat_endif:
    /* m = min(m, f) */
    minsd   %xmm10, %xmm15

    incq    %r13
    jmp     flat_loop
flat_loop_end:
    movsd   %xmm15, -88(%rsp)   /* flattening result */

    /* ---- reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---- */
    movq    -16(%rsp), %rbx
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r14          /* &Q(c,0) base */
    movsd   -88(%rsp), %xmm15   /* f */

    xorq    %r15, %r15          /* v = 0 */
recon_vloop:
    cmpq    $7, %r15
    jge     recon_done

    movq    %r15, %rax
    imulq   $8, %rax, %rax
    movq    %r14, %rbx
    /* s0..s4 */
    movsd   -112(%rbx,%rax), %xmm0   /* s0 = Q(i-2,v) */
    movsd   -56(%rbx,%rax), %xmm1    /* s1 = Q(i-1,v) */
    movsd   (%rbx,%rax), %xmm2       /* s2 = Q(i,v) */
    movsd   56(%rbx,%rax), %xmm3     /* s3 = Q(i+1,v) */
    movsd   112(%rbx,%rax), %xmm4    /* s4 = Q(i+2,v) */

    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6     /* 2*s1 */
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5     /* t */
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc4(%rip), %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    addsd   %xmm6, %xmm7    /* u */
    /* b1 = 13/12*t*t + 0.25*u*u */
    mulsd   %xmm5, %xmm5    /* t*t */
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm7, %xmm7    /* u*u */
    mulsd   .Lc025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm8    /* b1 */

    /* t = s1 - 2*s2 + s3 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    /* u = s1 - s3 */
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm9    /* b2 */

    /* t = s2 - 2*s3 + s4 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    /* u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10   /* b3 */

    /* tau = |b1 - b3| */
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labsmask(%rip), %xmm11  /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd   %xmm8, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm8   /* b1 final */

    movsd   %xmm9, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm9   /* b2 final */

    movsd   %xmm10, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm10  /* b3 final */

    /* ---- up computation ---- */
    movsd   %xmm8, %xmm11
    mulsd   .Lc0_1(%rip), %xmm11   /* a1 = 0.1*b1 */
    movsd   %xmm9, %xmm12
    mulsd   .Lc0_6(%rip), %xmm12   /* a2 = 0.6*b2 */
    movsd   %xmm10, %xmm13
    mulsd   .Lc0_3(%rip), %xmm13   /* a3 = 0.3*b3 */
    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm14, %xmm0          /* inv */

    /* poly1 = 2/6*s0 -7/6*s1 +11/6*s2 */
    movsd   %xmm0, %xmm14   /* save inv */
    movq    %xmm0, %r8      /* not used, just reuse regs; we'll recompute s via spilled values on stack is complex; use xmm regs with stack spill for s0..s4 */
    /* spill s0..s4 to stack to free registers since we need them repeatedly */
    movsd   -112(%rbx,%rax), %xmm1
    movsd   %xmm1, -200(%rsp)   /* s0 */
    movsd   -56(%rbx,%rax), %xmm1
    movsd   %xmm1, -208(%rsp)   /* s1 */
    movsd   (%rbx,%rax), %xmm1
    movsd   %xmm1, -216(%rsp)   /* s2 */
    movsd   56(%rbx,%rax), %xmm1
    movsd   %xmm1, -224(%rsp)   /* s3 */
    movsd   112(%rbx,%rax), %xmm1
    movsd   %xmm1, -232(%rsp)   /* s4 */
    movsd   %xmm14, -240(%rsp)  /* inv */
    movsd   %xmm11, -248(%rsp)  /* a1 */
    movsd   %xmm12, -256(%rsp)  /* a2 */
    movsd   %xmm13, -264(%rsp)  /* a3 */

    /* poly for a1 term */
    movsd   -200(%rsp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   -208(%rsp), %xmm2
    mulsd   .Lcm7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rsp), %xmm2
    mulsd   .Lc11_6(%rip), %xmm2
    addsd   %xmm2, %xmm1        /* poly1 */
    mulsd   -240(%rsp), %xmm1
    mulsd   -248(%rsp), %xmm1   /* inv*a1*poly1 */
    movsd   %xmm1, %xmm3        /* accum up */

    movsd   -208(%rsp), %xmm1
    mulsd   .Lcm1_6(%rip), %xmm1
    movsd   -216(%rsp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -224(%rsp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1        /* poly2 */
    mulsd   -240(%rsp), %xmm1
    mulsd   -256(%rsp), %xmm1
    addsd   %xmm1, %xmm3

    movsd   -216(%rsp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   -224(%rsp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -232(%rsp), %xmm2
    mulsd   .Lcm1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1        /* poly3 */
    mulsd   -240(%rsp), %xmm1
    mulsd   -264(%rsp), %xmm1
    addsd   %xmm1, %xmm3        /* up raw */

    /* up = f*up + (1-f)*s2 */
    movsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   -216(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -272(%rsp)   /* up */

    /* ---- um computation ---- */
    movsd   %xmm8, %xmm11
    mulsd   .Lc0_3(%rip), %xmm11   /* a1 = 0.3*b1 */
    movsd   %xmm9, %xmm12
    mulsd   .Lc0_6(%rip), %xmm12   /* a2 = 0.6*b2 */
    movsd   %xmm10, %xmm13
    mulsd   .Lc0_1(%rip), %xmm13   /* a3 = 0.1*b3 */
    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, -240(%rsp)
    movsd   %xmm11, -248(%rsp)
    movsd   %xmm12, -256(%rsp)
    movsd   %xmm13, -264(%rsp)

    movsd   -200(%rsp), %xmm1
    mulsd   .Lcm1_6(%rip), %xmm1
    movsd   -208(%rsp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rsp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -240(%rsp), %xmm1
    mulsd   -248(%rsp), %xmm1
    movsd   %xmm1, %xmm3

    movsd   -208(%rsp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   -216(%rsp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -224(%rsp), %xmm2
    mulsd   .Lcm1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -240(%rsp), %xmm1
    mulsd   -256(%rsp), %xmm1
    addsd   %xmm1, %xmm3

    movsd   -216(%rsp), %xmm1
    mulsd   .Lc11_6(%rip), %xmm1
    movsd   -224(%rsp), %xmm2
    mulsd   .Lcm7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -232(%rsp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -240(%rsp), %xmm1
    mulsd   -264(%rsp), %xmm1
    addsd   %xmm1, %xmm3        /* um raw */

    movsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   -216(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -280(%rsp)   /* um */

    /* if ((up-s2)*(s2-um) <= 0) up=s2, um=s2 */
    movsd   -272(%rsp), %xmm1
    movsd   -216(%rsp), %xmm2
    subsd   %xmm2, %xmm1        /* up - s2 */
    movsd   -216(%rsp), %xmm3
    movsd   -280(%rsp), %xmm4
    subsd   %xmm4, %xmm3        /* s2 - um */
    mulsd   %xmm3, %xmm1
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm1
    ja      recon_keep
    movsd   -216(%rsp), %xmm6
    movsd   %xmm6, -272(%rsp)
    movsd   -216(%rsp), %xmm6
    movsd   %xmm6, -280(%rsp)
recon_keep:
    /* store qp[v] = up (-272), qm[v] = um (-280) into arrays */
    movq    %r15, %r9
    imulq   $8, %r9, %r9
    movsd   -272(%rsp), %xmm7
    movsd   %xmm7, -384(%rsp,%r9)   /* qp array base -384 */
    movsd   -280(%rsp), %xmm7
    movsd   %xmm7, -456(%rsp,%r9)   /* qm array base -456 */

    incq    %r15
    jmp     recon_vloop

recon_done:
    /* clamp qp/qm DENS and PRES */
    movsd   -56(%rsp), %xmm0   /* smalldens */
    movsd   -384(%rsp), %xmm1  /* qp[DENS] */
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -384(%rsp)
    movsd   -64(%rsp), %xmm0   /* smallpres */
    movsd   -384+32(%rsp), %xmm1 /* qp[PRES] */
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -384+32(%rsp)
    movsd   -56(%rsp), %xmm0
    movsd   -456(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -456(%rsp)
    movsd   -64(%rsp), %xmm0
    movsd   -456+32(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -456+32(%rsp)

    /* if (c >= 0) do riemann + viscosity */
    movq    -80(%rsp), %rax
    cmpq    $0, %rax
    jl      skip_face

    /* a = &Q(c-1,0), b = &Q(c,0) */
    movq    -16(%rsp), %rbx
    movq    -80(%rsp), %rax
    leaq    3(%rax), %rcx       /* c-1+4 */
    imulq   $56, %rcx, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r8           /* a pointer */
    leaq    4(%rax), %rcx       /* c+4 */
    imulq   $56, %rcx, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r9           /* b pointer */

    /* F = flux + 5*c */
    movq    -40(%rsp), %r10
    movq    -80(%rsp), %rax
    imulq   $5, %rax, %rax
    leaq    (%r10,%rax,8), %r11  /* F pointer */

    /* determine hll flag: hybrid && (shock[c] || shock[c+1]) */
    xorq    %r14, %r14
    movq    -32(%rsp), %rax
    testq   %rax, %rax
    jz      hll_zero
    movq    -24(%rsp), %rbx
    movq    -80(%rsp), %rax
    leaq    1(%rax), %rcx       /* shock index c+1 (shock[i+1] for cell i=c) */
    movslq  (%rbx,%rcx,4), %rdx /* but shock is `long*` -> 8 bytes! */
    jmp     hll_check_fix
hll_zero:
    jmp     hll_done
hll_check_fix:
    /* redo properly: shock is long* (8 bytes elements) */
    movq    -24(%rsp), %rbx
    movq    -80(%rsp), %rax
    leaq    1(%rax), %rcx
    movq    (%rbx,%rcx,8), %rdx   /* shock[c+1] i.e shock index for cell c */
    leaq    2(%rax), %rsi
    movq    (%rbx,%rsi,8), %rsi   /* shock[c+2] i.e for cell c+1 */
    orq     %rsi, %rdx
    testq   %rdx, %rdx
    setnz   %r14b
    movzbq  %r14b, %r14
hll_done:

    /* save r8,r9,r10,r11,r14 across riemann call (inlined) */
    movq    %r8, -488(%rsp)   /* a */
    movq    %r9, -496(%rsp)   /* b */
    movq    %r11, -504(%rsp)  /* F */
    movq    %r14, -512(%rsp)  /* hll flag */

    /* ---- inline riemann(prevp, qm, hll, tiny, F) ---- */
    /* L = prevp (at -160 base? we define prevp array at offset -160.. let's use -160) */
    /* We'll store prevp persistently at fixed offset -160(%rsp)+8*v, size 7*8=56 */
    /* R = qm array at -456(%rsp) */

    movsd   -160(%rsp), %xmm0    /* rL */
    movsd   -160+8(%rsp), %xmm1  /* uL */
    movsd   -160+32(%rsp), %xmm2 /* pL */
    movsd   -456(%rsp), %xmm3    /* rR */
    movsd   -456+8(%rsp), %xmm4  /* uR */
    movsd   -456+32(%rsp), %xmm5 /* pR */

    movsd   -48(%rsp), %xmm6     /* tiny */

    /* check special-return condition */
    xorpd   %xmm7, %xmm7
    xor     %eax, %eax
    /* rL<tiny && rL>0 */
    comisd  %xmm6, %xmm0
    jae     rchk1
    comisd  %xmm7, %xmm0
    jbe     rchk1
    movl    $1, %eax
rchk1:
    comisd  %xmm6, %xmm3
    jae     rchk2
    comisd  %xmm7, %xmm3
    jbe     rchk2
    movl    $1, %eax
rchk2:
    comisd  %xmm6, %xmm2
    jae     rchk3
    comisd  %xmm7, %xmm2
    jbe     rchk3
    movl    $1, %eax
rchk3:
    comisd  %xmm6, %xmm5
    jae     rchk4
    comisd  %xmm7, %xmm5
    jbe     rchk4
    movl    $1, %eax
rchk4:
    testl   %eax, %eax
    jz      riemann_normal
    movq    -504(%rsp), %r11
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end

riemann_normal:
    /* reload (xmm regs may be clobbered) */
    movsd   -160(%rsp), %xmm0    /* rL */
    movsd   -160+8(%rsp), %xmm1  /* uL */
    movsd   -160+16(%rsp), %xmm8 /* vL */
    movsd   -160+24(%rsp), %xmm9 /* wL */
    movsd   -160+32(%rsp), %xmm2 /* pL */
    movsd   -160+40(%rsp), %xmm10 /* gamcL */
    movsd   -160+48(%rsp), %xmm11 /* rhoeL */

    movsd   -456(%rsp), %xmm3    /* rR */
    movsd   -456+8(%rsp), %xmm4  /* uR */
    movsd   -456+16(%rsp), %xmm12 /* vR */
    movsd   -456+24(%rsp), %xmm13 /* wR */
    movsd   -456+32(%rsp), %xmm5 /* pR */
    movsd   -456+40(%rsp), %xmm14 /* gamcR */
    movsd   -456+48(%rsp), %xmm15 /* rhoeR */

    /* spill all to stack with clear names for simplicity */
    movsd   %xmm0, -520(%rsp)  /* rL */
    movsd   %xmm1, -528(%rsp)  /* uL */
    movsd   %xmm8, -536(%rsp)  /* vL */
    movsd   %xmm9, -544(%rsp)  /* wL */
    movsd   %xmm2, -552(%rsp)  /* pL */
    movsd   %xmm10, -560(%rsp) /* gamcL */
    movsd   %xmm11, -568(%rsp) /* rhoeL */
    movsd   %xmm3, -576(%rsp)  /* rR */
    movsd   %xmm4, -584(%rsp)  /* uR */
    movsd   %xmm12, -592(%rsp) /* vR */
    movsd   %xmm13, -600(%rsp) /* wR */
    movsd   %xmm5, -608(%rsp)  /* pR */
    movsd   %xmm14, -616(%rsp) /* gamcR */
    movsd   %xmm15, -624(%rsp) /* rhoeR */

    /* cL = sqrt(gamcL*pL/rL) */
    movsd   -560(%rsp), %xmm0
    mulsd   -552(%rsp), %xmm0
    divsd   -520(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -632(%rsp)  /* cL */

    movsd   -616(%rsp), %xmm0
    mulsd   -608(%rsp), %xmm0
    divsd   -576(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -640(%rsp)  /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   -528(%rsp), %xmm0
    subsd   -632(%rsp), %xmm0
    movsd   -584(%rsp), %xmm1
    subsd   -640(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -648(%rsp)  /* SL */

    movsd   -528(%rsp), %xmm0
    addsd   -632(%rsp), %xmm0
    movsd   -584(%rsp), %xmm1
    addsd   -640(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -656(%rsp)  /* SR */

    /* u2L, u2R */
    movsd   -528(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -536(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -544(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -664(%rsp)  /* u2L */

    movsd   -584(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -592(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -600(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -672(%rsp)  /* u2R */

    /* UL[0..4] at -680.. (5*8=40 bytes) ; UR at -720.. ; FL at -760.. ; FR at -800.. */
    movsd   -520(%rsp), %xmm0
    movsd   %xmm0, -680(%rsp)       /* UL0 = rL */
    movsd   -520(%rsp), %xmm0
    mulsd   -528(%rsp), %xmm0
    movsd   %xmm0, -688(%rsp)       /* UL1 = rL*uL */
    movsd   -520(%rsp), %xmm0
    mulsd   -536(%rsp), %xmm0
    movsd   %xmm0, -696(%rsp)       /* UL2 */
    movsd   -520(%rsp), %xmm0
    mulsd   -544(%rsp), %xmm0
    movsd   %xmm0, -704(%rsp)       /* UL3 */
    movsd   -664(%rsp), %xmm0
    mulsd   .Lc05(%rip), %xmm0
    mulsd   -520(%rsp), %xmm0
    addsd   -568(%rsp), %xmm0
    movsd   %xmm0, -712(%rsp)       /* UL4 */

    movsd   -576(%rsp), %xmm0
    movsd   %xmm0, -720(%rsp)       /* UR0 */
    movsd   -576(%rsp), %xmm0
    mulsd   -584(%rsp), %xmm0
    movsd   %xmm0, -728(%rsp)       /* UR1 */
    movsd   -576(%rsp), %xmm0
    mulsd   -592(%rsp), %xmm0
    movsd   %xmm0, -736(%rsp)       /* UR2 */
    movsd   -576(%rsp), %xmm0
    mulsd   -600(%rsp), %xmm0
    movsd   %xmm0, -744(%rsp)       /* UR3 */
    movsd   -672(%rsp), %xmm0
    mulsd   .Lc05(%rip), %xmm0
    mulsd   -576(%rsp), %xmm0
    addsd   -624(%rsp), %xmm0
    movsd   %xmm0, -752(%rsp)       /* UR4 */

    /* FL */
    movsd   -520(%rsp), %xmm0
    mulsd   -528(%rsp), %xmm0
    movsd   %xmm0, -760(%rsp)      /* FL0 = rL*uL */
    movsd   %xmm0, %xmm1
    mulsd   -528(%rsp), %xmm1
    addsd   -552(%rsp), %xmm1
    movsd   %xmm1, -768(%rsp)      /* FL1 */
    movsd   -760(%rsp), %xmm1
    mulsd   -536(%rsp), %xmm1
    movsd   %xmm1, -776(%rsp)      /* FL2 */
    movsd   -760(%rsp), %xmm1
    mulsd   -544(%rsp), %xmm1
    movsd   %xmm1, -784(%rsp)      /* FL3 */
    movsd   -712(%rsp), %xmm1
    addsd   -552(%rsp), %xmm1
    mulsd   -528(%rsp), %xmm1
    movsd   %xmm1, -792(%rsp)      /* FL4 */

    movsd   -576(%rsp), %xmm0
    mulsd   -584(%rsp), %xmm0
    movsd   %xmm0, -800(%rsp)      /* FR0 */
    movsd   %xmm0, %xmm1
    mulsd   -584(%rsp), %xmm1
    addsd   -608(%rsp), %xmm1
    movsd   %xmm1, -808(%rsp)      /* FR1 */
    movsd   -800(%rsp), %xmm1
    mulsd   -592(%rsp), %xmm1
    movsd   %xmm1, -816(%rsp)      /* FR2 */
    movsd   -800(%rsp), %xmm1
    mulsd   -600(%rsp), %xmm1
    movsd   %xmm1, -824(%rsp)      /* FR3 */
    movsd   -752(%rsp), %xmm1
    addsd   -608(%rsp), %xmm1
    mulsd   -584(%rsp), %xmm1
    movsd   %xmm1, -832(%rsp)      /* FR4 */

    movq    -512(%rsp), %rax
    testq   %rax, %rax
    jz      riemann_hllc

    /* HLL path */
    xorpd   %xmm0, %xmm0
    comisd  -648(%rsp), %xmm0
    /* SL>0 ? */
    movsd   -648(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      hll_useFL
    movsd   -656(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      hll_useFR
    jmp     hll_mix
hll_useFL:
    movq    -504(%rsp), %r11
    movsd   -760(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -768(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -776(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -784(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -792(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hll_useFR:
    movq    -504(%rsp), %r11
    movsd   -800(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -808(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -816(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -824(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -832(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hll_mix:
    movq    -504(%rsp), %r11
    movsd   -656(%rsp), %xmm9   /* SR */
    movsd   -648(%rsp), %xmm10  /* SL */
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11      /* SR-SL */
    movsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm12      /* SR*SL */
    xorq    %rcx, %rcx
hll_mix_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   -760(%rsp,%rdx), %xmm0  /* FL */
    mulsd   %xmm9, %xmm0
    movsd   -800(%rsp,%rdx), %xmm1  /* FR */
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -720(%rsp,%rdx), %xmm2  /* UR */
    movsd   -680(%rsp,%rdx), %xmm3  /* UL */
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hll_mix_loop

riemann_hllc:
    /* if SL>=0: F=FL */
    movsd   -648(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_notSL
    movq    -504(%rsp), %r11
    movsd   -760(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -768(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -776(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -784(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -792(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hllc_notSL:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   -656(%rsp), %xmm0
    subsd   -584(%rsp), %xmm0      /* SR-uR */
    movsd   -576(%rsp), %xmm1
    mulsd   -584(%rsp), %xmm1      /* rR*uR */
    mulsd   %xmm0, %xmm1           /* rR*uR*(SR-uR) */
    movsd   -648(%rsp), %xmm2
    subsd   -528(%rsp), %xmm2      /* SL-uL */
    movsd   -520(%rsp), %xmm3
    mulsd   -528(%rsp), %xmm3
    mulsd   %xmm2, %xmm3           /* rL*uL*(SL-uL) */
    subsd   %xmm3, %xmm1
    addsd   -552(%rsp), %xmm1      /* +pL */
    subsd   -608(%rsp), %xmm1      /* -pR */
    movsd   %xmm1, -840(%rsp)      /* numerator */

    movsd   -656(%rsp), %xmm0
    subsd   -584(%rsp), %xmm0
    mulsd   -576(%rsp), %xmm0      /* rR*(SR-uR) */
    movsd   -648(%rsp), %xmm1
    subsd   -528(%rsp), %xmm1
    mulsd   -520(%rsp), %xmm1      /* rL*(SL-uL) */
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -848(%rsp)      /* denominator */

    movsd   -840(%rsp), %xmm0
    divsd   -848(%rsp), %xmm0
    movsd   %xmm0, -856(%rsp)      /* qs */

    movsd   -648(%rsp), %xmm0
    subsd   -528(%rsp), %xmm0
    movsd   %xmm0, -864(%rsp)      /* nL = SL-uL */
    movsd   -648(%rsp), %xmm0
    subsd   -856(%rsp), %xmm0
    movsd   %xmm0, -872(%rsp)      /* dL = SL-qs */
    movsd   -656(%rsp), %xmm0
    subsd   -584(%rsp), %xmm0
    movsd   %xmm0, -880(%rsp)      /* nR */
    movsd   -656(%rsp), %xmm0
    subsd   -856(%rsp), %xmm0
    movsd   %xmm0, -888(%rsp)      /* dR */

    /* ps = rL*nL*(qs-uL) + pL */
    movsd   -856(%rsp), %xmm0
    subsd   -528(%rsp), %xmm0      /* qs-uL */
    mulsd   -864(%rsp), %xmm0      /* *nL */
    mulsd   -520(%rsp), %xmm0      /* *rL */
    addsd   -552(%rsp), %xmm0
    movsd   %xmm0, -896(%rsp)      /* ps */

    movsd   -856(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_qsneg

    /* qs>=0: S=SL, U=UL, FF=FL */
    movsd   -648(%rsp), %xmm0
    movsd   %xmm0, -904(%rsp)      /* S */
    /* US0 = UL0*nL/dL */
    movsd   -680(%rsp), %xmm0
    mulsd   -864(%rsp), %xmm0
    divsd   -872(%rsp), %xmm0
    movsd   %xmm0, -912(%rsp)      /* US0 */
    movsd   %xmm0, %xmm1
    mulsd   -856(%rsp), %xmm1
    movsd   %xmm1, -920(%rsp)      /* US1 */
    movsd   -696(%rsp), %xmm0
    mulsd   -864(%rsp), %xmm0
    divsd   -872(%rsp), %xmm0
    movsd   %xmm0, -928(%rsp)      /* US2 */
    movsd   -704(%rsp), %xmm0
    mulsd   -864(%rsp), %xmm0
    divsd   -872(%rsp), %xmm0
    movsd   %xmm0, -936(%rsp)      /* US3 */
    movsd   -712(%rsp), %xmm0
    mulsd   -864(%rsp), %xmm0
    divsd   -872(%rsp), %xmm0
    movsd   -896(%rsp), %xmm1
    mulsd   -856(%rsp), %xmm1
    movsd   -552(%rsp), %xmm2
    mulsd   -528(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   -872(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -944(%rsp)      /* US4 */

    /* F = FF + S*(US-U) for v=0..4, using FL,UL */
    movq    -504(%rsp), %r11
    movsd   -904(%rsp), %xmm9       /* S */
    xorq    %rcx, %rcx
hllc_L_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   -912(%rsp,%rdx), %xmm0  /* US */
    movsd   -680(%rsp,%rdx), %xmm1  /* U = UL */
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -760(%rsp,%rdx), %xmm1  /* FF = FL */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hllc_L_loop

hllc_qsneg:
    movsd   -656(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_use_FR_only

    /* SR>=0: S=SR, U=UR, FF=FR */
    movsd   -656(%rsp), %xmm0
    movsd   %xmm0, -904(%rsp)
    movsd   -720(%rsp), %xmm0
    mulsd   -880(%rsp), %xmm0
    divsd   -888(%rsp), %xmm0
    movsd   %xmm0, -912(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   -856(%rsp), %xmm1
    movsd   %xmm1, -920(%rsp)
    movsd   -736(%rsp), %xmm0
    mulsd   -880(%rsp), %xmm0
    divsd   -888(%rsp), %xmm0
    movsd   %xmm0, -928(%rsp)
    movsd   -744(%rsp), %xmm0
    mulsd   -880(%rsp), %xmm0
    divsd   -888(%rsp), %xmm0
    movsd   %xmm0, -936(%rsp)
    movsd   -752(%rsp), %xmm0
    mulsd   -880(%rsp), %xmm0
    divsd   -888(%rsp), %xmm0
    movsd   -896(%rsp), %xmm1
    mulsd   -856(%rsp), %xmm1
    movsd   -608(%rsp), %xmm2
    mulsd   -584(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   -888(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -944(%rsp)

    movq    -504(%rsp), %r11
    movsd   -904(%rsp), %xmm9
    xorq    %rcx, %rcx
hllc_R_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   -912(%rsp,%rdx), %xmm0
    movsd   -720(%rsp,%rdx), %xmm1  /* UR */
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -800(%rsp,%rdx), %xmm1  /* FR */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hllc_R_loop

hllc_use_FR_only:
    movq    -504(%rsp), %r11
    movsd   -800(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -808(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -816(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -824(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -832(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)

riemann_end:
    /* ---- viscosity addition ---- */
    movq    -488(%rsp), %r8    /* a */
    movq    -496(%rsp), %r9    /* b */
    movq    -504(%rsp), %r11   /* F */

    movsd   Q_VELX(%r9), %xmm0  /* b VELX */
    movsd   Q_VELX(%r8), %xmm1  /* a VELX */
    subsd   %xmm1, %xmm0        /* b-a */
    xorpd   %xmm2, %xmm2
    subsd   %xmm0, %xmm2        /* d = -(b-a) */
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2        /* max(d,0) */
    movsd   -72(%rsp), %xmm4    /* cvisc */
    mulsd   %xmm2, %xmm4        /* avisc */

    movsd   Q_VELX(%r8), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   Q_VELY(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   Q_VELZ(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc05(%rip), %xmm5
    mulsd   Q_DENS(%r8), %xmm5
    addsd   Q_RHOE(%r8), %xmm5
    movsd   %xmm5, -952(%rsp)   /* ea */

    movsd   Q_VELX(%r9), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   Q_VELY(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   Q_VELZ(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc05(%rip), %xmm5
    mulsd   Q_DENS(%r9), %xmm5
    addsd   Q_RHOE(%r9), %xmm5
    movsd   %xmm5, -960(%rsp)   /* eb */

    /* F0 += avisc*(aDENS - bDENS) */
    movsd   Q_DENS(%r8), %xmm5
    subsd   Q_DENS(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   (%r11), %xmm5
    movsd   %xmm5, (%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELX(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELX(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   8(%r11), %xmm5
    movsd   %xmm5, 8(%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELY(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELY(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   16(%r11), %xmm5
    movsd   %xmm5, 16(%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELZ(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELZ(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   24(%r11), %xmm5
    movsd   %xmm5, 24(%r11)

    movsd   -952(%rsp), %xmm5
    subsd   -960(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   32(%r11), %xmm5
    movsd   %xmm5, 32(%r11)

skip_face:
    /* prevp[v] = qp[v] for v=0..6 */
    movq    $0, %rcx
copy_prevp:
    cmpq    $7, %rcx
    jge     copy_prevp_done
    movq    %rcx, %rax
    imulq   $8, %rax, %rax
    movsd   -384(%rsp,%rax), %xmm0
    movsd   %xmm0, -160(%rsp,%rax)
    incq    %rcx
    jmp     copy_prevp
copy_prevp_done:

    incq    -80(%rsp)
    jmp     faceflux_loop

faceflux_done:
    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_faceflux, .-spark_faceflux

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.Lone:      .double 1.0
.Leps99:    .double 1e-99
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc050:     .double 0.5
.Lc010:     .double 0.10
.Lc4:       .double 4.0
.Lc3:       .double 3.0
.L13_12:    .double 1.0833333333333333
.Lc025:     .double 0.25
.Lc1e_36:   .double 1e-36
.Lc0_1:     .double 0.1
.Lc0_6:     .double 0.6
.Lc0_3:     .double 0.3
.Lc2_6:     .double 0.3333333333333333
.Lcm7_6:    .double -1.1666666666666667
.Lc11_6:    .double 1.8333333333333333
.Lcm1_6:    .double -0.16666666666666666
.Lc5_6:     .double 0.8333333333333334
.Lc05:      .double 0.5
