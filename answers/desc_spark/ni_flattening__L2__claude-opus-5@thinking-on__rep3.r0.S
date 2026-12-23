	.text
	.globl ni_flattening
	.type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q (points at cell -2), rdx = flat
 *
 * cell i field v  ->  q[7*(i+2)+v]  ->  byte offset 56*i + 8*v + 112 from q
 */
ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	/* ---- constants (ymm8..ymm15) ---- */
	vbroadcastsd	.LChalf(%rip), %ymm8	/* 0.75 - 0.25 = 0.5          */
	vbroadcastsd	.LC075(%rip),  %ymm9	/* 0.75                       */
	vbroadcastsd	.LCden(%rip),  %ymm10	/* 0.85 - 0.75                */
	vbroadcastsd	.LC085(%rip),  %ymm11	/* 0.85                       */
	vbroadcastsd	.LCabs(%rip),  %ymm12	/* abs mask                   */
	vbroadcastsd	.LCeta(%rip),  %ymm13	/* eta = 1e-99                */
	vbroadcastsd	.LCone(%rip),  %ymm14	/* 1.0                        */
	vxorpd	%ymm15, %ymm15, %ymm15		/* 0.0                        */

	movq	%rdi, %rcx
	andq	$-4, %rcx			/* vectorized element count   */
	jz	.Ltail

	.p2align 4
.Lblock:
	/* A = [p_{i-2}, p_{i-1}, p_i, p_{i+1}] */
	vmovsd	32(%rsi), %xmm0
	vmovhpd	88(%rsi), %xmm0, %xmm0
	vmovsd	144(%rsi), %xmm3
	vmovhpd	200(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm0, %ymm0

	/* B = [p_{i+2}, p_{i+3}, p_{i+4}, p_{i+5}] */
	vmovsd	256(%rsi), %xmm1
	vmovhpd	312(%rsi), %xmm1, %xmm1
	vmovsd	368(%rsi), %xmm3
	vmovhpd	424(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm1, %ymm1

	vperm2f128 $0x21, %ymm1, %ymm0, %ymm2	/* C  = p_i   .. p_{i+3} */
	vshufpd	$5, %ymm2, %ymm0, %ymm3		/* pm1 = p_{i-1}..p_{i+2} */
	vshufpd	$5, %ymm1, %ymm2, %ymm4		/* p1  = p_{i+1}..p_{i+4} */

	/* dp = |p_{i+1} - p_{i-1}| */
	vsubpd	%ymm3, %ymm4, %ymm4
	vandpd	%ymm12, %ymm4, %ymm4

	/* den = max(eta, |p_{i+2} - p_{i-2}|) */
	vsubpd	%ymm0, %ymm1, %ymm5
	vandpd	%ymm12, %ymm5, %ymm5
	vmaxpd	%ymm13, %ymm5, %ymm5

	/* a = max(0, min(1, (0.85 - dp/den)/(0.85-0.75))) */
	vdivpd	%ymm5, %ymm4, %ymm6
	vsubpd	%ymm6, %ymm11, %ymm6
	vdivpd	%ymm10, %ymm6, %ymm6
	vminpd	%ymm14, %ymm6, %ymm6
	vmaxpd	%ymm15, %ymm6, %ymm6

	/* gamma_i (cells i..i+3) */
	vmovsd	152(%rsi), %xmm7
	vmovhpd	208(%rsi), %xmm7, %xmm7
	vmovsd	264(%rsi), %xmm3
	vmovhpd	320(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm7, %ymm7

	/* Z = dp/(gamma_i*p_i) ; t = min(1,(0.75-Z)/(0.75-0.25)) ; f = max(a,t) */
	vmulpd	%ymm2, %ymm7, %ymm7
	vdivpd	%ymm7, %ymm4, %ymm4
	vsubpd	%ymm4, %ymm9, %ymm4
	vdivpd	%ymm8, %ymm4, %ymm4
	vminpd	%ymm14, %ymm4, %ymm4
	vmaxpd	%ymm6, %ymm4, %ymm4

	/* u_i (cells i..i+3) */
	vmovsd	120(%rsi), %xmm5
	vmovhpd	176(%rsi), %xmm5, %xmm5
	vmovsd	232(%rsi), %xmm3
	vmovhpd	288(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm5, %ymm5

	/* u_{i+1} (cells i..i+3) */
	vmovsd	176(%rsi), %xmm6
	vmovhpd	232(%rsi), %xmm6, %xmm6
	vmovsd	288(%rsi), %xmm3
	vmovhpd	344(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm6, %ymm6

	/* flat = (u_{i+1} < u_i) ? f : 1.0 */
	vcmpltpd %ymm5, %ymm6, %ymm6
	vblendvpd %ymm6, %ymm4, %ymm14, %ymm7
	vmovupd	%ymm7, (%rdx)

	addq	$224, %rsi			/* 4 cells */
	addq	$32, %rdx
	subq	$4, %rcx
	jnz	.Lblock

.Ltail:
	andq	$3, %rdi
	jz	.Ldone

	.p2align 4
.Lscalar:
	/* dp = |p_{i+1} - p_{i-1}| */
	vmovsd	200(%rsi), %xmm0
	vsubsd	88(%rsi), %xmm0, %xmm0
	vandpd	%xmm12, %xmm0, %xmm0

	/* den = max(eta, |p_{i+2} - p_{i-2}|) */
	vmovsd	256(%rsi), %xmm1
	vsubsd	32(%rsi), %xmm1, %xmm1
	vandpd	%xmm12, %xmm1, %xmm1
	vmaxsd	%xmm13, %xmm1, %xmm1

	/* a */
	vdivsd	%xmm1, %xmm0, %xmm2
	vsubsd	%xmm2, %xmm11, %xmm2
	vdivsd	%xmm10, %xmm2, %xmm2
	vminsd	%xmm14, %xmm2, %xmm2
	vmaxsd	%xmm15, %xmm2, %xmm2

	/* Z, t, f */
	vmovsd	152(%rsi), %xmm3
	vmulsd	144(%rsi), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm0
	vsubsd	%xmm0, %xmm9, %xmm0
	vdivsd	%xmm8, %xmm0, %xmm0
	vminsd	%xmm14, %xmm0, %xmm0
	vmaxsd	%xmm2, %xmm0, %xmm0

	/* select */
	vmovsd	176(%rsi), %xmm4		/* u_{i+1} */
	vmovsd	120(%rsi), %xmm5		/* u_i     */
	vcmpltsd %xmm5, %xmm4, %xmm4
	vblendvpd %xmm4, %xmm0, %xmm14, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	ni_flattening, .-ni_flattening

	.section .rodata
	.p2align 3
.LCabs:		.quad	0x7fffffffffffffff
.LCeta:		.double	1e-99
.LCone:		.double	1.0
.LC085:		.double	0.85
.LCden:		.quad	0x3fb9999999999998	/* 0.85 - 0.75 */
.LC075:		.double	0.75
.LChalf:	.double	0.5

	.section .note.GNU-stack,"",@progbits
