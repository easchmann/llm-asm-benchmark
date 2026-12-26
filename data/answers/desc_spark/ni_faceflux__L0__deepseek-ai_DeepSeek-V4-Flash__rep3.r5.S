	.file	"ni_faceflux.S"
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	endbr64
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$760, %rsp

	/* store arguments */
	movq	%rdi, -104(%rbp)    /* n */
	movq	%rsi, -112(%rbp)    /* q */
	movq	%rdx, -120(%rbp)    /* shock */
	movl	%ecx, -124(%rbp)    /* hybrid */
	movsd	%xmm0, -136(%rbp)   /* tiny */
	movsd	%xmm1, -144(%rbp)   /* smalldens */
	movsd	%xmm2, -152(%rbp)   /* smallpres */
	movsd	%xmm3, -160(%rbp)   /* cvisc */
	movq	16(%rbp), %rax
	movq	%rax, -168(%rbp)    /* flux */

	/* initialize prevp[7] with cell 0 of q */
	movq	-112(%rbp), %rax
	leaq	21(%rax), %rcx
	movsd	(%rcx), %xmm0
	movsd	%xmm0, -80(%rbp)
	movsd	8(%rcx), %xmm0
	movsd	%xmm0, -72(%rbp)
	movsd	16(%rcx), %xmm0
	movsd	%xmm0, -64(%rbp)
	movsd	24(%rcx), %xmm0
	movsd	%xmm0, -56(%rbp)
	movsd	32(%rcx), %xmm0
	movsd	%xmm0, -48(%rbp)
	movsd	40(%rcx), %xmm0
	movsd	%xmm0, -40(%rbp)
	movsd	48(%rcx), %xmm0
	movsd	%xmm0, -32(%rbp)

	movq	$-1, -96(%rbp)      /* c = -1 */

.Lloop:
	movq	-96(%rbp), %rax
	cmpq	-104(%rbp), %rax
	jg	.Ldone

	/* ---------- flattening(q, c) -> %xmm8 ---------- */
	movq	-96(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	leaq	(%rdx,%rdx,8), %rdx
	movq	-112(%rbp), %rcx
	addq	%rdx, %rcx

	/* dp = Q(c+1,PRES)-Q(c-1,PRES) */
	movsd	21*8(%rcx), %xmm0
	movsd	-5*8(%rcx), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm2
	andpd	.Labsmask(%rip), %xmm2

	/* dp2 = Q(c+2,PRES)-Q(c-2,PRES) */
	movsd	28*8(%rcx), %xmm3
	movsd	-12*8(%rcx), %xmm4
	subsd	%xmm4, %xmm3
	andpd	.Labsmask(%rip), %xmm3

	movsd	.L1e99(%rip), %xmm5
	maxsd	%xmm5, %xmm3
	divsd	%xmm3, %xmm2         /* b */

	/* z = dp_abs / (GAMC*PRES) */
	movsd	40*8(%rcx), %xmm3
	mulsd	32*8(%rcx), %xmm3
	divsd	%xmm3, %xmm2         /* z */

	/* a = (0.85 - b)/0.10 */
	movsd	.L085(%rip), %xmm7
	subsd	%xmm2, %xmm7
	divsd	.L010(%rip), %xmm7

	xorpd	%xmm5, %xmm5
	maxsd	%xmm5, %xmm7
	movsd	.L1(%rip), %xmm5
	minsd	%xmm5, %xmm7         /* a in xmm7 */

	/* check Q(c+1,VELX) < Q(c,VELX) */
	movsd	13*8(%rcx), %xmm0
	movsd	5*8(%rcx), %xmm1
	comisd	%xmm1, %xmm0
	jae	.Lno_vel

	/* compute z again for fz */
	movsd	21*8(%rcx), %xmm0
	movsd	-5*8(%rcx), %xmm1
	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	movsd	40*8(%rcx), %xmm3
	mulsd	32*8(%rcx), %xmm3
	divsd	%xmm3, %xmm0           /* z */

	movsd	.L075(%rip), %xmm2
	subsd	%xmm0, %xmm2
	divsd	.L050(%rip), %xmm2
	movsd	.L1(%rip), %xmm3
	minsd	%xmm3, %xmm2           /* fz */
	maxsd	%xmm7, %xmm2           /* max(a, fz) */
	movapd	%xmm2, %xmm7
.Lno_vel:
	movsd	.L1(%rip), %xmm0
	minsd	%xmm0, %xmm7
	movapd	%xmm7, %xmm8           /* f in xmm8 */

	/* ---------- reconstruct(q, c, f, smalldens, smallpres, &qm, &qp) ---------- */
	leaq	-360(%rbp), %rdi       /* qm */
	leaq	-456(%rbp), %rsi       /* qp */
	movl	$0, %r8d
.Lrecon_loop:
	cmpl	$7, %r8d
	jge	.Lrecon_done

	movslq	%r8d, %r9
	imulq	$8, %r9, %r9
	movq	-96(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	leaq	(%rdx,%rdx,8), %rdx
	movq	-112(%rbp), %rcx
	addq	%rdx, %rcx

	movsd	-112(%rcx,%r9), %xmm0   /* s0 */
	movsd	-56(%rcx,%r9), %xmm1    /* s1 */
	movsd	(%rcx,%r9), %xmm2       /* s2 */
	movsd	56(%rcx,%r9), %xmm3     /* s3 */
	movsd	112(%rcx,%r9), %xmm4    /* s4 */

	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.L7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.L11(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	.L6(%rip), %xmm5

	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	xorpd	%xmm6, %xmm6
	subsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	.L5(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	divsd	.L6(%rip), %xmm6

	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	movapd	%xmm3, %xmm10
	mulsd	.L5(%rip), %xmm10
	addsd	%xmm10, %xmm7
	subsd	%xmm4, %xmm7
	divsd	.L6(%rip), %xmm7

	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	xorpd	%xmm10, %xmm10
	subsd	%xmm0, %xmm10
	movapd	%xmm1, %xmm11
	mulsd	.L5(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm2, %xmm11
	addsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm10
	divsd	.L6(%rip), %xmm10

	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	movapd	%xmm1, %xmm11
	addsd	%xmm1, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.L5(%rip), %xmm12
	addsd	%xmm12, %xmm11
	subsd	%xmm3, %xmm11
	divsd	.L6(%rip), %xmm11

	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movapd	%xmm2, %xmm12
	mulsd	.L11(%rip), %xmm12
	movapd	%xmm3, %xmm13
	mulsd	.L7(%rip), %xmm13
	subsd	%xmm13, %xmm12
	movapd	%xmm4, %xmm13
	addsd	%xmm4, %xmm13
	addsd	%xmm13, %xmm12
	divsd	.L6(%rip), %xmm12

	/* b1 */
	movapd	%xmm0, %xmm9
	subsd	%xmm1, %xmm9
	subsd	%xmm1, %xmm9
	addsd	%xmm2, %xmm9
	movapd	%xmm9, %xmm13
	mulsd	%xmm9, %xmm13
	mulsd	.L13_12(%rip), %xmm13
	movapd	%xmm0, %xmm14
	subsd	%xmm1, %xmm14
	subsd	%xmm1, %xmm14
	subsd	%xmm1, %xmm14
	addsd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	.L025(%rip), %xmm14
	addsd	%xmm13, %xmm14   /* b1 */

	/* b2 */
	movapd	%xmm1, %xmm9
	subsd	%xmm2, %xmm9
	subsd	%xmm2, %xmm9
	addsd	%xmm3, %xmm9
	movapd	%xmm9, %xmm13
	mulsd	%xmm9, %xmm13
	mulsd	.L13_12(%rip), %xmm13
	movapd	%xmm1, %xmm15
	subsd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	mulsd	.L025(%rip), %xmm15
	addsd	%xmm13, %xmm15   /* b2 */

	/* b3 */
	movapd	%xmm2, %xmm9
	subsd	%xmm3, %xmm9
	subsd	%xmm3, %xmm9
	addsd	%xmm4, %xmm9
	movapd	%xmm9, %xmm13
	mulsd	%xmm9, %xmm13
	mulsd	.L13_12(%rip), %xmm13
	movapd	%xmm2, %xmm0
	mulsd	.L3(%rip), %xmm0
	subsd	%xmm3, %xmm0
	subsd	%xmm3, %xmm0
	subsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.L025(%rip), %xmm0
	addsd	%xmm13, %xmm0   /* b3 */

	/* tau = fabs(b1-b3) */
	movapd	%xmm14, %xmm13
	subsd	%xmm0, %xmm13
	andpd	.Labsmask(%rip), %xmm13

	/* adjust b's: b1 = 1 + tau/(b1+1e-36) etc */
	movsd	.L1e36(%rip), %xmm4
	movapd	%xmm14, %xmm9
	addsd	%xmm4, %xmm9
	divsd	%xmm9, %xmm13
	movsd	.L1(%rip), %xmm9
	addsd	%xmm13, %xmm9
	movapd	%xmm9, %xmm14   /* b1 */

	movapd	%xmm15, %xmm9
	addsd	%xmm4, %xmm9
	divsd	%xmm9, %xmm13
	movsd	.L1(%rip), %xmm9
	addsd	%xmm13, %xmm9
	movapd	%xmm9, %xmm15   /* b2 */

	movapd	%xmm0, %xmm9
	addsd	%xmm4, %xmm9
	divsd	%xmm9, %xmm13
	movsd	.L1(%rip), %xmm9
	addsd	%xmm13, %xmm9
	movapd	%xmm9, %xmm0   /* b3 */

	/* weights */
	movsd	.L01(%rip), %xmm4
	mulsd	%xmm14, %xmm4    /* w1 */
	movsd	.L06(%rip), %xmm9
	mulsd	%xmm15, %xmm9    /* w2 */
	movsd	.L03(%rip), %xmm13
	mulsd	%xmm0, %xmm13    /* w3 */
	movapd	%xmm4, %xmm1
	addsd	%xmm9, %xmm1
	addsd	%xmm13, %xmm1    /* sum for up */

	/* up = (w1*cp1 + w2*cp2 + w3*cp3)/sum */
	movapd	%xmm5, %xmm2
	mulsd	%xmm4, %xmm2
	movapd	%xmm6, %xmm3
	mulsd	%xmm9, %xmm3
	addsd	%xmm3, %xmm2
	movapd	%xmm7, %xmm3
	mulsd	%xmm13, %xmm3
	addsd	%xmm3, %xmm2
	divsd	%xmm1, %xmm2   /* up */

	/* weights for um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 */
	movsd	.L03(%rip), %xmm4
	mulsd	%xmm14, %xmm4    /* w1 */
	movsd	.L06(%rip), %xmm9
	mulsd	%xmm15, %xmm9    /* w2 */
	movsd	.L01(%rip), %xmm13
	mulsd	%xmm0, %xmm13    /* w3 */
	movapd	%xmm4, %xmm1
	addsd	%xmm9, %xmm1
	addsd	%xmm13, %xmm1    /* sum for um */

	/* um = (w1*cm1 + w2*cm2 + w3*cm3)/sum */
	movapd	%xmm10, %xmm3
	mulsd	%xmm4, %xmm3
	movapd	%xmm11, %xmm0
	mulsd	%xmm9, %xmm0
	addsd	%xmm0, %xmm3
	movapd	%xmm12, %xmm0
	mulsd	%xmm13, %xmm0
	addsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3   /* um */

	/* blend with f: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2 */
	movapd	%xmm8, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	.L1(%rip), %xmm1
	subsd	%xmm8, %xmm1
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdi,%r9)   /* qm[v] = um */

	movapd	%xmm8, %xmm0
	mulsd	%xmm2, %xmm0
	movsd	.L1(%rip), %xmm1
	subsd	%xmm8, %xmm1
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rsi,%r9)   /* qp[v] = up */

	/* monotonicity check: if ((up-s2)*(s2-um) <= 0) { um = up = s2 } */
	subsd	%xmm2, %xmm0       /* up - s2 */
	movapd	%xmm2, %xmm1
	subsd	%xmm3, %xmm1       /* s2 - um */
	mulsd	%xmm1, %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.Lmono_ok
	movsd	%xmm2, (%rdi,%r9)
	movsd	%xmm2, (%rsi,%r9)
.Lmono_ok:

	inc	%r8d
	jmp	.Lrecon_loop
.Lrecon_done:

	/* apply density/pressure clamps */
	movsd	-144(%rbp), %xmm0   /* smalldens */
	movsd	-360(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.skip1
	movsd	%xmm0, -360(%rbp)
.skip1:
	movsd	-152(%rbp), %xmm0   /* smallpres */
	movsd	-392(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.skip2
	movsd	%xmm0, -392(%rbp)
.skip2:
	movsd	-144(%rbp), %xmm0
	movsd	-456(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.skip3
	movsd	%xmm0, -456(%rbp)
.skip3:
	movsd	-152(%rbp), %xmm0
	movsd	-488(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.skip4
	movsd	%xmm0, -488(%rbp)
.skip4:

	/* ---- riemann + flux ---- */
	/* if (c >= 0) compute flux */
	movq	-96(%rbp), %rax
	testq	%rax, %rax
	js	.Lskip_flux

	/* riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) */
	/* arguments: prevp at -80, qm at -360, hybrid at -124, shock at -120, c at -96, tiny at -136, F at flux+5*c */
	movq	-120(%rbp), %rax
	movq	-96(%rbp), %rcx
	movq	(%rax,%rcx,8), %rdx
	movq	8(%rax,%rcx,8), %rsi
	orq	%rsi, %rdx
	testq	%rdx, %rdx
	je	.Lhll_false
	movl	-124(%rbp), %eax
	testl	%eax, %eax
	je	.Lhll_false
	movl	$1, %r12d
	jmp	.Lhll_done
.Lhll_false:
	movl	$0, %r12d
.Lhll_done:

	/* check tiny: m = min(dens, pres) across L,R */
	movsd	-80(%rbp), %xmm0   /* L[DENS] */
	movsd	-360(%rbp), %xmm1  /* R[DENS] */
	minsd	%xmm1, %xmm0
	movsd	-40(%rbp), %xmm1   /* L[PRES] */
	minsd	%xmm1, %xmm0
	movsd	-328(%rbp), %xmm1  /* R[PRES] */
	minsd	%xmm1, %xmm0
	movsd	-136(%rbp), %xmm1  /* tiny */
	comisd	%xmm1, %xmm0
	jae	.Lnot_tiny
	/* F = 0 */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx  /* flux + 5*c */
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rdx)
	movsd	%xmm0, 8(%rdx)
	movsd	%xmm0, 16(%rdx)
	movsd	%xmm0, 24(%rdx)
	movsd	%xmm0, 32(%rdx)
	jmp	.Lflux_done
.Lnot_tiny:

	/* compute al, ar, sl, sr */
	movsd	-40(%rbp), %xmm0   /* L[PRES] */
	mulsd	-16(%rbp), %xmm0   /* L[GAMC] */
	movsd	-80(%rbp), %xmm1   /* L[DENS] */
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm2       /* al */
	movsd	-328(%rbp), %xmm0  /* R[PRES] */
	mulsd	-304(%rbp), %xmm0  /* R[GAMC] */
	movsd	-360(%rbp), %xmm1  /* R[DENS] */
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm3       /* ar */
	movsd	-72(%rbp), %xmm0   /* L[VELX] */
	subsd	%xmm2, %xmm0
	movsd	-352(%rbp), %xmm1  /* R[VELX] */
	subsd	%xmm3, %xmm1
	minsd	%xmm1, %xmm0       /* sl */
	movsd	-72(%rbp), %xmm1
	addsd	%xmm2, %xmm1
	movsd	-352(%rbp), %xmm4
	addsd	%xmm3, %xmm4
	maxsd	%xmm4, %xmm1       /* sr */

	/* cons(L, ul) - compute ul[0..4] */
	movsd	-80(%rbp), %xmm2    /* L[DENS] */
	movsd	%xmm2, -520(%rbp)   /* ul[0] */
	movsd	-72(%rbp), %xmm3    /* L[VELX] */
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -512(%rbp)   /* ul[1] */
	movsd	-64(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -504(%rbp)   /* ul[2] */
	movsd	-56(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -496(%rbp)   /* ul[3] */
	movsd	-72(%rbp), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	-64(%rbp), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	-56(%rbp), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.L05(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	-32(%rbp), %xmm4   /* L[RHOE] */
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -488(%rbp)   /* ul[4] */

	/* cons(R, ur) */
	movsd	-360(%rbp), %xmm2
	movsd	%xmm2, -480(%rbp)   /* ur[0] */
	movsd	-352(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -472(%rbp)   /* ur[1] */
	movsd	-344(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -464(%rbp)   /* ur[2] */
	movsd	-336(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -456(%rbp)   /* ur[3] */
	movsd	-352(%rbp), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	-344(%rbp), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	-336(%rbp), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	mulsd	.L05(%rip), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	-312(%rbp), %xmm4   /* R[RHOE] */
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -448(%rbp)   /* ur[4] */

	/* phys(L, ul, fl): fl[v] = ul[v]*un, un=L[VELX]; fl[1]+=L[PRES]; fl[4] = (ul[4]+L[PRES])*un */
	movsd	-72(%rbp), %xmm2   /* un */
	movsd	-520(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -600(%rbp)  /* fl[0] */
	movsd	-512(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	-40(%rbp), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -592(%rbp)  /* fl[1] */
	movsd	-504(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -584(%rbp)  /* fl[2] */
	movsd	-496(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -576(%rbp)  /* fl[3] */
	movsd	-488(%rbp), %xmm3
	movsd	-40(%rbp), %xmm4
	addsd	%xmm4, %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -568(%rbp)  /* fl[4] */

	/* phys(R, ur, fr) */
	movsd	-352(%rbp), %xmm2  /* un */
	movsd	-480(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -560(%rbp)  /* fr[0] */
	movsd	-472(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	-328(%rbp), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, -552(%rbp)  /* fr[1] */
	movsd	-464(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -544(%rbp)  /* fr[2] */
	movsd	-456(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -536(%rbp)  /* fr[3] */
	movsd	-448(%rbp), %xmm3
	movsd	-328(%rbp), %xmm4
	addsd	%xmm4, %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -528(%rbp)  /* fr[4] */

	/* dispatch on hll, sl, sr */
	testl	%r12d, %r12d
	je	.Lnot_hll
	/* hll = 1 */
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm0
	jbe	.Lhll_sl_not_pos
	/* sl > 0: F = fl */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movsd	-600(%rbp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	-592(%rbp), %xmm0
	movsd	%xmm0, 8(%rdx)
	movsd	-584(%rbp), %xmm0
	movsd	%xmm0, 16(%rdx)
	movsd	-576(%rbp), %xmm0
	movsd	%xmm0, 24(%rdx)
	movsd	-568(%rbp), %xmm0
	movsd	%xmm0, 32(%rdx)
	jmp	.Lflux_done
.Lhll_sl_not_pos:
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm1
	jae	.Lhll_sr_not_neg
	/* sr < 0: F = fr */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movsd	-560(%rbp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	-552(%rbp), %xmm0
	movsd	%xmm0, 8(%rdx)
	movsd	-544(%rbp), %xmm0
	movsd	%xmm0, 16(%rdx)
	movsd	-536(%rbp), %xmm0
	movsd	%xmm0, 24(%rdx)
	movsd	-528(%rbp), %xmm0
	movsd	%xmm0, 32(%rdx)
	jmp	.Lflux_done
.Lhll_sr_not_neg:
	/* else: F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl) */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movl	$0, %r13d
.Lhll_loop:
	cmpl	$5, %r13d
	jge	.Lflux_done
	movslq	%r13d, %r14
	imulq	$8, %r14, %r14
	movsd	-600(%rbp,%r14), %xmm2  /* fl[v] */
	mulsd	%xmm1, %xmm2              /* sr*fl */
	movsd	-560(%rbp,%r14), %xmm3   /* fr[v] */
	mulsd	%xmm0, %xmm3              /* sl*fr */
	subsd	%xmm3, %xmm2
	movsd	-480(%rbp,%r14), %xmm3  /* ur[v] */
	movsd	-520(%rbp,%r14), %xmm4  /* ul[v] */
	subsd	%xmm4, %xmm3
	mulsd	%xmm0, %xmm3             /* sl*(ur-ul) */
	mulsd	%xmm1, %xmm3             /* sr*sl*(ur-ul) */
	addsd	%xmm3, %xmm2
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm3, %xmm2
	movsd	%xmm2, (%rdx,%r14)
	inc	%r13d
	jmp	.Lhll_loop
	jmp	.Lflux_done
.Lnot_hll:
	/* hll = 0 */
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm0
	jb	.Lsl_not_ge
	/* sl >= 0: F = fl */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movsd	-600(%rbp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	-592(%rbp), %xmm0
	movsd	%xmm0, 8(%rdx)
	movsd	-584(%rbp), %xmm0
	movsd	%xmm0, 16(%rdx)
	movsd	-576(%rbp), %xmm0
	movsd	%xmm0, 24(%rdx)
	movsd	-568(%rbp), %xmm0
	movsd	%xmm0, 32(%rdx)
	jmp	.Lflux_done
.Lsl_not_ge:
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm1
	jae	.Lsr_not_neg2
	/* sr < 0: F = fr */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movsd	-560(%rbp), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	-552(%rbp), %xmm0
	movsd	%xmm0, 8(%rdx)
	movsd	-544(%rbp), %xmm0
	movsd	%xmm0, 16(%rdx)
	movsd	-536(%rbp), %xmm0
	movsd	%xmm0, 24(%rdx)
	movsd	-528(%rbp), %xmm0
	movsd	%xmm0, 32(%rdx)
	jmp	.Lflux_done
.Lsr_not_neg2:
	/* else: exact Riemann solve */
	/* lm = L[DENS]*(sl - L[VELX]) */
	movsd	-80(%rbp), %xmm2
	movsd	-72(%rbp), %xmm3
	subsd	%xmm3, %xmm0   /* sl - L[VELX] */
	mulsd	%xmm2, %xmm0   /* lm */
	/* rm = R[DENS]*(sr - R[VELX]) */
	movsd	-360(%rbp), %xmm2
	movsd	-352(%rbp), %xmm3
	subsd	%xmm3, %xmm1   /* sr - R[VELX] */
	mulsd	%xmm2, %xmm1   /* rm */
	/* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES])/(rm-lm) */
	movsd	-352(%rbp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	-72(%rbp), %xmm3
	mulsd	%xmm0, %xmm3
	subsd	%xmm3, %xmm2
	movsd	-40(%rbp), %xmm3
	addsd	%xmm3, %xmm2
	movsd	-328(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm3, %xmm2   /* contact */
	/* pstar = lm*(contact - L[VELX]) + L[PRES] */
	movsd	-72(%rbp), %xmm3
	subsd	%xmm3, %xmm2   /* contact - L[VELX] */
	mulsd	%xmm0, %xmm2
	movsd	-40(%rbp), %xmm3
	addsd	%xmm3, %xmm2   /* pstar */
	xorpd	%xmm3, %xmm3
	comisd	%xmm3, %xmm0   /* compare lm vs 0 -- actually need contact >= 0 */
	/* recompute contact properly */
	movsd	-352(%rbp), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	-72(%rbp), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	movsd	-40(%rbp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	-328(%rbp), %xmm5
	subsd	%xmm5, %xmm4
	movapd	%xmm1, %xmm5
	subsd	%xmm0, %xmm5
	divsd	%xmm5, %xmm4   /* contact */
	xorpd	%xmm5, %xmm5
	comisd	%xmm5, %xmm4
	jb	.Lcontact_neg

	/* contact >= 0: star(L, ul, sl, contact, pstar, us) */
	movsd	-72(%rbp), %xmm5   /* un = L[VELX] */
	subsd	%xmm5, %xmm0       /* sl - un */
	movsd	-80(%rbp), %xmm6
	mulsd	%xmm0, %xmm6       /* numer = sl - L[VELX] */
	movapd	%xmm4, %xmm7
	subsd	%xmm5, %xmm7       /* denom = contact - L[VELX] */
	divsd	%xmm7, %xmm6       /* us[0] */
	movsd	%xmm6, -680(%rbp)
	movsd	-504(%rbp), %xmm6  /* ul[2] */
	mulsd	%xmm0, %xmm6
	divsd	%xmm7, %xmm6
	movsd	%xmm6, -664(%rbp)  /* us[2] */
	movsd	-496(%rbp), %xmm6  /* ul[3] */
	mulsd	%xmm0, %xmm6
	divsd	%xmm7, %xmm6
	movsd	%xmm6, -656(%rbp)  /* us[3] */
	movsd	-680(%rbp), %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, -672(%rbp)  /* us[1] */
	movsd	-488(%rbp), %xmm6  /* ul[4] */
	mulsd	%xmm0, %xmm6
	movapd	%xmm2, %xmm7       /* pstar */
	mulsd	%xmm4, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-40(%rbp), %xmm7
	mulsd	%xmm5, %xmm7
	subsd	%xmm7, %xmm6
	movapd	%xmm4, %xmm7
	subsd	%xmm5, %xmm7
	divsd	%xmm7, %xmm6
	movsd	%xmm6, -648(%rbp)  /* us[4] */
	/* F = fl + sl*(us - ul) */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movl	$0, %r13d
.Lstar_loop1:
	cmpl	$5, %r13d
	jge	.Lflux_done
	movslq	%r13d, %r14
	imulq	$8, %r14, %r14
	movsd	-680(%rbp,%r14), %xmm6  /* us[v] */
	movsd	-520(%rbp,%r14), %xmm7  /* ul[v] */
	subsd	%xmm7, %xmm6
	mulsd	%xmm0, %xmm6            /* sl*(us-ul) */
	movsd	-600(%rbp,%r14), %xmm7  /* fl[v] */
	addsd	%xmm7, %xmm6
	movsd	%xmm6, (%rdx,%r14)
	inc	%r13d
	jmp	.Lstar_loop1
	jmp	.Lflux_done
.Lcontact_neg:
	/* contact < 0: star(R, ur, sr, contact, pstar, us) */
	movsd	-352(%rbp), %xmm5  /* un = R[VELX] */
	subsd	%xmm5, %xmm1       /* sr - un */
	movsd	-360(%rbp), %xmm6
	mulsd	%xmm1, %xmm6       /* numer = sr - R[VELX] */
	movapd	%xmm4, %xmm7
	subsd	%xmm5, %xmm7       /* denom = contact - R[VELX] */
	divsd	%xmm7, %xmm6       /* us[0] */
	movsd	%xmm6, -680(%rbp)
	movsd	-464(%rbp), %xmm6  /* ur[2] */
	mulsd	%xmm1, %xmm6
	divsd	%xmm7, %xmm6
	movsd	%xmm6, -664(%rbp)  /* us[2] */
	movsd	-456(%rbp), %xmm6  /* ur[3] */
	mulsd	%xmm1, %xmm6
	divsd	%xmm7, %xmm6
	movsd	%xmm6, -656(%rbp)  /* us[3] */
	movsd	-680(%rbp), %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, -672(%rbp)  /* us[1] */
	movsd	-448(%rbp), %xmm6  /* ur[4] */
	mulsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7       /* pstar */
	mulsd	%xmm4, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-328(%rbp), %xmm7
	mulsd	%xmm5, %xmm7
	subsd	%xmm7, %xmm6
	movapd	%xmm4, %xmm7
	subsd	%xmm5, %xmm7
	divsd	%xmm7, %xmm6
	movsd	%xmm6, -648(%rbp)  /* us[4] */
	/* F = fr + sr*(us - ur) */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movl	$0, %r13d
.Lstar_loop2:
	cmpl	$5, %r13d
	jge	.Lflux_done
	movslq	%r13d, %r14
	imulq	$8, %r14, %r14
	movsd	-680(%rbp,%r14), %xmm6  /* us[v] */
	movsd	-480(%rbp,%r14), %xmm7  /* ur[v] */
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6            /* sr*(us-ur) */
	movsd	-560(%rbp,%r14), %xmm7  /* fr[v] */
	addsd	%xmm7, %xmm6
	movsd	%xmm6, (%rdx,%r14)
	inc	%r13d
	jmp	.Lstar_loop2

.Lflux_done:
	/* cvisc != 0.0: add viscous flux */
	movsd	-160(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm0, %xmm1
	je	.Lskip_cvisc
	/* d = a[VELX] - b[VELX], a = Q(c-1,0), b = Q(c,0) */
	movq	-96(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	leaq	(%rdx,%rdx,8), %rdx
	movq	-112(%rbp), %rcx
	addq	%rdx, %rcx
	movsd	-3*8(%rcx), %xmm0   /* Q(c-1, VELX) */
	movsd	5*8(%rcx), %xmm1    /* Q(c, VELX) */
	subsd	%xmm1, %xmm0        /* d */
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lnu_zero
	movsd	-160(%rbp), %xmm1
	mulsd	%xmm0, %xmm1        /* nu */
	/* cons(a, ua), cons(b, ub) */
	/* a = Q(c-1,0) */
	movq	-112(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	-21(%rax,%rcx,8), %rdx
	mulsd	%rcx, %rdx
	leaq	(%rdx,%rdx,8), %rdx
	addq	%rax, %rdx
	/* recompute properly */
	movq	-112(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	0(,%rcx,8), %rdx
	leaq	(%rdx,%rdx,8), %rdx
	addq	%rax, %rdx
	subq	$56, %rdx           /* Q(c-1) */
	movsd	(%rdx), %xmm0       /* a[DENS] */
	movsd	%xmm0, -700(%rbp)   /* ua[0] */
	movsd	8(%rdx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, -692(%rbp)   /* ua[1] */
	movsd	16(%rdx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, -684(%rbp)   /* ua[2] */
	movsd	24(%rdx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, -676(%rbp)   /* ua[3] */
	movsd	8(%rdx), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rdx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rdx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	.L05(%rip), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	48(%rdx), %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, -668(%rbp)   /* ua[4] */
	/* b = Q(c,0) */
	movq	-112(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	0(,%rcx,8), %rdx
	leaq	(%rdx,%rdx,8), %rdx
	addq	%rax, %rdx
	movsd	(%rdx), %xmm0       /* b[DENS] */
	movsd	%xmm0, -660(%rbp)   /* ub[0] */
	movsd	8(%rdx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, -652(%rbp)   /* ub[1] */
	movsd	16(%rdx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, -644(%rbp)   /* ub[2] */
	movsd	24(%rdx), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, -636(%rbp)   /* ub[3] */
	movsd	8(%rdx), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rdx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rdx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	mulsd	.L05(%rip), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	48(%rdx), %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, -628(%rbp)   /* ub[4] */
	/* F[v] += nu*(ua[v] - ub[v]) */
	movq	-168(%rbp), %rax
	movq	-96(%rbp), %rcx
	leaq	(%rax,%rcx,8), %rdx
	leaq	(%rdx,%rdx,4), %rdx
	movl	$0, %r13d
.Lcvisc_loop:
	cmpl	$5, %r13d
	jge	.Lskip_cvisc
	movslq	%r13d, %r14
	imulq	$8, %r14, %r14
	movsd	-700(%rbp,%r14), %xmm0  /* ua[v] */
	movsd	-660(%rbp,%r14), %xmm1  /* ub[v] */
	subsd	%xmm1, %xmm0
	mulsd	%xmm1, %xmm0            /* nu*(ua-ub) -- use xmm1 as nu */
	/* oops, need nu; recompute */
	movq	-96(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	leaq	(%rdx,%rdx,8), %rdx
	movq	-112(%rbp), %rcx
	addq	%rdx, %rcx
	movsd	-3*8(%rcx), %xmm7
	movsd	5*8(%rcx), %xmm6
	subsd	%xmm6, %xmm7
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm7
	jbe	.Lnu_zero2
	movsd	-160(%rbp), %xmm6
	mulsd	%xmm7, %xmm6   /* nu */
	movsd	-700(%rbp,%r14), %xmm0
	movsd	-660(%rbp,%r14), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm6, %xmm0
	movsd	(%rdx,%r14), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx,%r14)
.Lnu_zero2:
	inc	%r13d
	jmp	.Lcvisc_loop
.Lnu_zero:
.Lskip_cvisc:
	.jmp	.Lnext_c

.Lskip_flux:
.Lnext_c:
	/* update prevp = qp */
	movq	-456(%rbp), %rax
	movsd	(%rax), %xmm0
	movsd	%xmm0, -80(%rbp)
	movsd	8(%rax), %xmm0
	movsd	%xmm0, -72(%rbp)
	movsd	16(%rax), %xmm0
	movsd	%xmm0, -64(%rbp)
	movsd	24(%rax), %xmm0
	movsd	%xmm0, -56(%rbp)
	movsd	32(%rax), %xmm0
	movsd	%xmm0, -48(%rbp)
	movsd	40(%rax), %xmm0
	movsd	%xmm0, -40(%rbp)
	movsd	48(%rax), %xmm0
	movsd	%xmm0, -32(%rbp)

	movq	-96(%rbp), %rax
	incq	%rax
	movq	%rax, -96(%rbp)
	jmp	.Lloop
.Ldone:
	addq	$760, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section .rodata
.Labsmask:
	.quad	0x7fffffffffffffff
.L1e99:
	.double	1e-99
.L085:
	.double	0.85
.L010:
	.double	0.10
.L075:
	.double	0.75
.L050:
	.double	0.50
.L1:
	.double	1.0
.L6:
	.double	6.0
.L7:
	.double	7.0
.L11:
	.double	11.0
.L5:
	.double	5.0
.L13_12:
	.double	1.0833333333333333
.L025:
	.double	0.25
.L3:
	.double	3.0
.L01:
	.double	0.1
.L06:
	.double	0.6
.L03:
	.double	0.3
.L1e36:
	.double	1e-36
.L05:
	.double	0.5
	.section .note.GNU-stack,"",@progbits
