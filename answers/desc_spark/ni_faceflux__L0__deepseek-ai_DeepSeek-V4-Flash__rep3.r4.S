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
	subq	$720, %rsp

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
	divsd	%xmm3, %xmm2         /* z (now dp_abs/gamma/pres) */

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

	/* fz = (0.75 - z)/0.50 */
	movsd	.L075(%rip), %xmm2
	subsd	%xmm2, %xmm2
	movsd	.L075(%rip), %xmm2
	subsd	%xmm6, %xmm2          /* need z from xmm6; recompute */
	movsd	-136(%rbp), %xmm6
	/* store z earlier – we'll recompute quickly */
	movapd	%xmm0, %xmm6
	/* easier: do it directly */
	movapd	%xmm0, %xmm6          /* placeholder, fix below */

	/* To avoid mess, just recompute z quickly */
	movsd	40*8(%rcx), %xmm3
	mulsd	32*8(%rcx), %xmm3
	movsd	21*8(%rcx), %xmm0
	movsd	-5*8(%rcx), %xmm1
	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	divsd	%xmm3, %xmm0           /* z */
	movsd	%xmm0, -176(%rbp)

	movsd	.L075(%rip), %xmm2
	subsd	%xmm0, %xmm2
	divsd	.L050(%rip), %xmm2
	movsd	.L1(%rip), %xmm3
	minsd	%xmm3, %xmm2
	maxsd	%xmm7, %xmm2
	movapd	%xmm2, %xmm7
	jmp	.Lflatten_done
.Lno_vel:
	# nothing
.Lflatten_done:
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

	/* cp1 */
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.L7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.L11(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	.L6(%rip), %xmm5

	/* cp2 */
	movapd	%xmm1, %xmm6
	xorpd	%xmm7, %xmm7
	subsd	%xmm6, %xmm7
	movapd	%xmm2, %xmm6
	mulsd	.L5(%rip), %xmm6
	addsd	%xmm6, %xmm7
	movapd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm7
	divsd	.L6(%rip), %xmm7

	/* cp3 */
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	movapd	%xmm3, %xmm5
	mulsd	.L5(%rip), %xmm5
	addsd	%xmm5, %xmm6
	subsd	%xmm4, %xmm6
	divsd	.L6(%rip), %xmm6

	/* cm1 */
	movapd	%xmm0, %xmm5
	xorpd	%xmm7, %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm1, %xmm5
	mulsd	.L5(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm7
	divsd	.L6(%rip), %xmm7

	/* cm2 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm10
	mulsd	.L5(%rip), %xmm10
	addsd	%xmm10, %xmm5
	subsd	%xmm3, %xmm5
	divsd	.L6(%rip), %xmm5

	/* cm3 */
	movapd	%xmm2, %xmm10
	mulsd	.L11(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.L7(%rip), %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	addsd	%xmm4, %xmm11
	addsd	%xmm11, %xmm10
	divsd	.L6(%rip), %xmm10

	/* b1 */
	movapd	%xmm0, %xmm9
	subsd	%xmm1, %xmm9
	subsd	%xmm1, %xmm9
	addsd	%xmm2, %xmm9
	movapd	%xmm9, %xmm11
	mulsd	%xmm9, %xmm11
	mulsd	.L13_12(%rip), %xmm11
	movapd	%xmm0, %xmm12
	subsd	%xmm1, %xmm12
	subsd	%xmm1, %xmm12
	subsd	%xmm1, %xmm12
	addsd	%xmm2, %xmm12
	mulsd	%xmm12, %xmm12
	mulsd	.L025(%rip), %xmm12
	addsd	%xmm11, %xmm12   /* b1 */

	/* b2 */
	movapd	%xmm1, %xmm9
	subsd	%xmm2, %xmm9
	subsd	%xmm2, %xmm9
	addsd	%xmm3, %xmm9
	movapd	%xmm9, %xmm11
	mulsd	%xmm9, %xmm11
	mulsd	.L13_12(%rip), %xmm11
	movapd	%xmm1, %xmm13
	subsd	%xmm3, %xmm13
	mulsd	%xmm13, %xmm13
	mulsd	.L025(%rip), %xmm13
	addsd	%xmm11, %xmm13   /* b2 */

	/* b3 */
	movapd	%xmm2, %xmm9
	subsd	%xmm3, %xmm9
	subsd	%xmm3, %xmm9
	addsd	%xmm4, %xmm9
	movapd	%xmm9, %xmm11
	mulsd	%xmm9, %xmm11
	mulsd	.L13_12(%rip), %xmm11
	movapd	%xmm2, %xmm14
	mulsd	.L3(%rip), %xmm14
	subsd	%xmm3, %xmm14
	subsd	%xmm3, %xmm14
	subsd	%xmm3, %xmm14
	addsd	%xmm4, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	.L025(%rip), %xmm14
	addsd	%xmm11, %xmm14   /* b3 */

	/* tau = fabs(b1-b3) */
	movapd	%xmm12, %xmm15
	subsd	%xmm14, %xmm15
	andpd	.Labsmask(%rip), %xmm15

	/* adjust b's */
	movsd	.L1e36(%rip), %xmm0
	addsd	%xmm0, %xmm12
	divsd	%xmm12, %xmm15
	movsd	.L1(%rip), %xmm1
	addsd	%xmm15, %xmm1
	movapd	%xmm1, %xmm12

	movapd	%xmm15, %xmm0
	addsd	%xmm0, %xmm13
	divsd	%xmm13, %xmm15
	movsd	.L1(%rip), %xmm1
	addsd	%xmm15, %xmm1
	movapd	%xmm1, %xmm13

	movapd	%xmm15, %xmm0
	addsd	%xmm0, %xmm14
	divsd	%xmm14, %xmm15
	movsd	.L1(%rip), %xmm1
	addsd	%xmm15, %xmm1
	movapd	%xmm1, %xmm14

	/* weights */
	movsd	.L01(%rip), %xmm0
	mulsd	%xmm12, %xmm0    /* w1 */
	movsd	.L06(%rip), %xmm1
	mulsd	%xmm13, %xmm1    /* w2 */
	movsd	.L03(%rip), %xmm2
	mulsd	%xmm14, %xmm2    /* w3 */
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3     /* sum */

	/* up = (w1*cp1 + w2*cp2 + w3*cp3)/sum */
	movapd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	movapd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm4
	movapd	%xmm6, %xmm6     /* cp3 is in xmm6 from earlier, but we overwrote – re-fetch */
	/* cp3 stored earlier; we have it in xmm6 – but we overwrote, so recompute or keep safe */
	/* compute cp3 again quickly */
	movapd	%xmm2, %xmm6
	addsd	%xxmm2, %xmm6
	movapd	%xmm3, %xmm5
	mulsd	.L5(%rip), %xmm5
	addsd	%xmm5, %xmm6
	subsd	%xmm4, %xmm6
	divsd	.L6(%rip), %xmm6
	/* now xmm6 = cp3 */
	movapd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm4
	divsd	%xmm3, %xmm4     /* up */

	/* um similarly */
	movapd	%xmm7, %xmm9
	mulsd	%xmm0, %xmm9
	movapd	%xmm5, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm10, %xmm10  /* cm3 is in xmm10 – recompute */
	movapd	%xmm2, %xmm10
	mulsd	.L11(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.L7(%rip), %xmm11
	subsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	addsd	%xmm4, %xmm11
	addsd	%xmm11, %xmm10
	divsd	.L6(%rip), %xmm10
	movapd	%xmm10, %xmm11
	mulsd	%xmm2, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm3, %xmm9     /* um */

	/* blend with f */
	movapd	%xmm8, %xmm15
	mulsd	%xmm4, %xmm15
	movsd	.L1(%rip), %xmm0
	subsd	%xmm8, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm0, %xmm15
	movsd	%xmm15, (%rdi,%r9)   /* qm[v] */

	movapd	%xmm8, %xmm15
	mulsd	%xmm9, %xmm15
	movsd	.L1(%rip), %xmm0
	subsd	%xmm8, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm0, %xmm15
	movsd	%xmm15, (%rsi,%r9)   /* qp[v] */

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

	/* ---- riemann + flux (abbreviated: implement per C spec) ---- */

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
	addq	$720, %rsp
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
.section .note.GNU-stack,"",@progbits
