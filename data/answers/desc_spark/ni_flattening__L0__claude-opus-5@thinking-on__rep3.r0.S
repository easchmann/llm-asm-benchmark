	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q (points at cell -2), rdx = flat
 *
 * For iteration i let P = q + 56*i  (byte address of cell i-2, field 0).
 * Byte offsets from P:
 *    Q(i-2,PRES) =  32      Q(i,VELX)   = 120
 *    Q(i-1,PRES) =  88      Q(i,PRES)   = 144
 *    Q(i+1,PRES) = 200      Q(i,GAMC)   = 152
 *    Q(i+2,PRES) = 256      Q(i+1,VELX) = 176
 */

/* build a 4-wide vector of field at byte offset \off for cells i..i+3 */
.macro	LOAD4 off, xd, yd, xt
	vmovsd	\off(%rsi), \xd
	vmovhpd	\off+56(%rsi), \xd, \xd
	vmovsd	\off+112(%rsi), \xt
	vmovhpd	\off+168(%rsi), \xt, \xt
	vinsertf128 $1, \xt, \yd, \yd
.endm

	.align	16
ni_flattening:
	mov	%rdi, %rcx
	test	%rcx, %rcx
	jle	.Ldone

	vbroadcastsd	.LCabs(%rip),  %ymm8	/* 0x7fff... abs mask   */
	vbroadcastsd	.LCeps(%rip),  %ymm9	/* 1e-99                */
	vbroadcastsd	.LCone(%rip),  %ymm10	/* 1.0                  */
	vbroadcastsd	.LC085(%rip),  %ymm11	/* 0.85                 */
	vbroadcastsd	.LC010(%rip),  %ymm12	/* 0.10                 */
	vbroadcastsd	.LC075(%rip),  %ymm13	/* 0.75                 */
	vxorpd	%ymm14, %ymm14, %ymm14		/* 0.0                  */

	cmp	$4, %rcx
	jl	.Ltail

	.align	16
.Lloop4:
	/* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
	LOAD4	200, %xmm0, %ymm0, %xmm7
	LOAD4	88,  %xmm1, %ymm1, %xmm7
	vsubpd	%ymm1, %ymm0, %ymm0
	vandpd	%ymm8, %ymm0, %ymm0		/* ymm0 = dp */

	/* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| */
	LOAD4	256, %xmm1, %ymm1, %xmm7
	LOAD4	32,  %xmm2, %ymm2, %xmm7
	vsubpd	%ymm2, %ymm1, %ymm1
	vandpd	%ymm8, %ymm1, %ymm1		/* ymm1 = dp2 */

	/* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
	vmaxpd	%ymm9, %ymm1, %ymm1
	vdivpd	%ymm1, %ymm0, %ymm1		/* ymm1 = b */

	/* a = clamp((0.85 - b)/0.10, 0, 1) */
	vsubpd	%ymm1, %ymm11, %ymm1
	vdivpd	%ymm12, %ymm1, %ymm1
	vminpd	%ymm10, %ymm1, %ymm1
	vmaxpd	%ymm14, %ymm1, %ymm1		/* ymm1 = a */

	/* z = dp / (gamc * pres) */
	LOAD4	152, %xmm2, %ymm2, %xmm7
	LOAD4	144, %xmm3, %ymm3, %xmm7
	vmulpd	%ymm3, %ymm2, %ymm2
	vdivpd	%ymm2, %ymm0, %ymm0		/* ymm0 = z */

	/* fz = min((0.75 - z)/0.50, 1.0)   ((x)/0.5 == x+x exactly) */
	vsubpd	%ymm0, %ymm13, %ymm0
	vaddpd	%ymm0, %ymm0, %ymm0
	vminpd	%ymm10, %ymm0, %ymm0		/* ymm0 = fz */

	/* t = a > fz ? a : fz */
	vmaxpd	%ymm0, %ymm1, %ymm2

	/* mask = Q(i+1,VELX) < Q(i,VELX) */
	LOAD4	176, %xmm3, %ymm3, %xmm7
	LOAD4	120, %xmm4, %ymm4, %xmm7
	vcmpltpd %ymm4, %ymm3, %ymm3

	/* f = mask ? t : 1.0 ; flat = min(f, 1.0) */
	vblendvpd %ymm3, %ymm2, %ymm10, %ymm0
	vminpd	%ymm10, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	add	$224, %rsi
	add	$32, %rdx
	sub	$4, %rcx
	cmp	$4, %rcx
	jge	.Lloop4

.Ltail:
	test	%rcx, %rcx
	jle	.Ldone

	.align	16
.Ltailloop:
	vmovsd	200(%rsi), %xmm0
	vsubsd	88(%rsi), %xmm0, %xmm0
	vandpd	%xmm8, %xmm0, %xmm0		/* dp */

	vmovsd	256(%rsi), %xmm1
	vsubsd	32(%rsi), %xmm1, %xmm1
	vandpd	%xmm8, %xmm1, %xmm1		/* dp2 */

	vmaxsd	%xmm9, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1		/* b */

	vsubsd	%xmm1, %xmm11, %xmm1
	vdivsd	%xmm12, %xmm1, %xmm1
	vminsd	%xmm10, %xmm1, %xmm1
	vmaxsd	%xmm14, %xmm1, %xmm1		/* a */

	vmovsd	152(%rsi), %xmm2
	vmulsd	144(%rsi), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm0, %xmm0		/* z */

	vsubsd	%xmm0, %xmm13, %xmm0
	vaddsd	%xmm0, %xmm0, %xmm0
	vminsd	%xmm10, %xmm0, %xmm0		/* fz */

	vmaxsd	%xmm0, %xmm1, %xmm2		/* t = max(a, fz) */

	vmovsd	176(%rsi), %xmm3
	vcmpltsd 120(%rsi), %xmm3, %xmm3	/* vx(i+1) < vx(i) */

	vblendvpd %xmm3, %xmm2, %xmm10, %xmm0
	vminsd	%xmm10, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	add	$56, %rsi
	add	$8, %rdx
	dec	%rcx
	jnz	.Ltailloop

.Ldone:
	vzeroupper
	ret
	.size	ni_flattening, .-ni_flattening

	.section .rodata
	.align	8
.LCabs:	.quad	0x7fffffffffffffff
.LCeps:	.double	1e-99
.LCone:	.double	1.0
.LC085:	.double	0.85
.LC010:	.double	0.10
.LC075:	.double	0.75
	.section .note.GNU-stack,"",@progbits
