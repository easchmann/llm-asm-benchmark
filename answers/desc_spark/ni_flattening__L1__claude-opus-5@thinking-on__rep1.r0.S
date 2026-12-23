	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

/* void ni_flattening(long n (rdi), const double *q (rsi), double *flat (rdx)) */

ni_flattening:
	testq	%rdi, %rdi
	jle	.Lret

	vbroadcastsd	.LC_one(%rip),  %ymm15		/* 1.0    */
	vbroadcastsd	.LC_abs(%rip),  %ymm14		/* absmask*/
	vbroadcastsd	.LC_085(%rip),  %ymm13		/* 0.85   */
	vbroadcastsd	.LC_010(%rip),  %ymm12		/* 0.10   */
	vbroadcastsd	.LC_075(%rip),  %ymm11		/* 0.75   */
	vbroadcastsd	.LC_tiny(%rip), %ymm10		/* 1e-99  */
	vxorpd	%ymm8, %ymm8, %ymm8			/* 0.0    */

	movq	%rdi, %rcx				/* cells remaining */

.Lchk4:
	cmpq	$4, %rcx
	jb	.Ltail

/* ---------------- 4 cells at a time ---------------- */
.Lmain:
	/* A = (P0,P1,P2,P3) = p[i0-2..i0+1] */
	vmovsd	32(%rsi), %xmm0
	vmovhpd	88(%rsi), %xmm0, %xmm0
	vmovsd	144(%rsi), %xmm1
	vmovhpd	200(%rsi), %xmm1, %xmm1
	vinsertf128 $1, %xmm1, %ymm0, %ymm0
	/* B = (P4,P5,P6,P7) = p[i0+2..i0+5] */
	vmovsd	256(%rsi), %xmm1
	vmovhpd	312(%rsi), %xmm1, %xmm1
	vmovsd	368(%rsi), %xmm2
	vmovhpd	424(%rsi), %xmm2, %xmm2
	vinsertf128 $1, %xmm2, %ymm1, %ymm1

	/* d2 = |p[i+2] - p[i-2]| = |B - A| */
	vsubpd	%ymm0, %ymm1, %ymm2
	vandpd	%ymm14, %ymm2, %ymm2

	/* V2 = p[i]   = (P2,P3,P4,P5) */
	vperm2f128 $0x21, %ymm1, %ymm0, %ymm3

	/* V1 = p[i-1] = (P1,P2,P3,P4) */
	vpermpd	$0x39, %ymm0, %ymm4
	vbroadcastsd 256(%rsi), %ymm5
	vblendpd $0x8, %ymm5, %ymm4, %ymm4

	/* V3 = p[i+1] = (P3,P4,P5,P6) */
	vpermpd	$0x90, %ymm1, %ymm5
	vbroadcastsd 200(%rsi), %ymm6
	vblendpd $0x1, %ymm6, %ymm5, %ymm5

	/* d1 = |p[i+1] - p[i-1]| */
	vsubpd	%ymm4, %ymm5, %ymm4
	vandpd	%ymm14, %ymm4, %ymm4

	/* b = d1 / max(d2, 1e-99) */
	vmaxpd	%ymm10, %ymm2, %ymm2
	vdivpd	%ymm2, %ymm4, %ymm6

	/* z = d1 / (gamma[i] * p[i]) */
	vmovsd	152(%rsi), %xmm0
	vmovhpd	208(%rsi), %xmm0, %xmm0
	vmovsd	264(%rsi), %xmm1
	vmovhpd	320(%rsi), %xmm1, %xmm1
	vinsertf128 $1, %xmm1, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm0, %ymm4, %ymm0

	/* a = max(0, min(1, (0.85 - b)/0.10)) */
	vsubpd	%ymm6, %ymm13, %ymm6
	vdivpd	%ymm12, %ymm6, %ymm6
	vminpd	%ymm15, %ymm6, %ymm6
	vmaxpd	%ymm8, %ymm6, %ymm6

	/* fc = max(a, min(1, (0.75 - z)/0.50)) */
	vsubpd	%ymm0, %ymm11, %ymm0
	vaddpd	%ymm0, %ymm0, %ymm0			/* /0.50 == *2 exactly */
	vminpd	%ymm15, %ymm0, %ymm0
	vmaxpd	%ymm6, %ymm0, %ymm0

	/* U0 = u[i], U1 = u[i+1] */
	vmovsd	120(%rsi), %xmm1
	vmovhpd	176(%rsi), %xmm1, %xmm1
	vmovsd	232(%rsi), %xmm3
	vmovhpd	288(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm1, %ymm1
	vmovsd	176(%rsi), %xmm2
	vmovhpd	232(%rsi), %xmm2, %xmm2
	vmovsd	288(%rsi), %xmm3
	vmovhpd	344(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2

	vcmpltpd %ymm1, %ymm2, %ymm3			/* u[i+1] < u[i] */
	vblendvpd %ymm3, %ymm0, %ymm15, %ymm0		/* f = mask ? fc : 1 */
	vminpd	%ymm15, %ymm0, %ymm0			/* min(1, f) */
	vmovupd	%ymm0, (%rdx)

	addq	$224, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lchk4

/* ---------------- scalar remainder ---------------- */
.Ltail:
	testq	%rcx, %rcx
	je	.Ldone
.Ltailloop:
	vmovsd	200(%rsi), %xmm0
	vsubsd	88(%rsi), %xmm0, %xmm0
	vandpd	%xmm14, %xmm0, %xmm0			/* d1 */

	vmovsd	256(%rsi), %xmm1
	vsubsd	32(%rsi), %xmm1, %xmm1
	vandpd	%xmm14, %xmm1, %xmm1			/* d2 */
	vmaxsd	%xmm10, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2			/* b */

	vmovsd	152(%rsi), %xmm3
	vmulsd	144(%rsi), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm3			/* z */

	vsubsd	%xmm2, %xmm13, %xmm2
	vdivsd	%xmm12, %xmm2, %xmm2
	vminsd	%xmm15, %xmm2, %xmm2
	vmaxsd	%xmm8, %xmm2, %xmm2			/* a */

	vsubsd	%xmm3, %xmm11, %xmm3
	vaddsd	%xmm3, %xmm3, %xmm3
	vminsd	%xmm15, %xmm3, %xmm3
	vmaxsd	%xmm2, %xmm3, %xmm3			/* fc */

	vmovsd	176(%rsi), %xmm4			/* u[i+1] */
	vmovsd	120(%rsi), %xmm5			/* u[i]   */
	vcmpltsd %xmm5, %xmm4, %xmm6
	vblendvpd %xmm6, %xmm3, %xmm15, %xmm3
	vminsd	%xmm15, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx)

	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Ltailloop

.Ldone:
	vzeroupper
.Lret:
	ret
	.size	ni_flattening, .-ni_flattening

	.section .rodata
	.align	8
.LC_one:	.quad	0x3ff0000000000000	/* 1.0  */
.LC_abs:	.quad	0x7fffffffffffffff	/* |x| mask */
.LC_085:	.quad	0x3feb333333333333	/* 0.85 */
.LC_010:	.quad	0x3fb999999999999a	/* 0.10 */
.LC_075:	.quad	0x3fe8000000000000	/* 0.75 */
.LC_tiny:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
