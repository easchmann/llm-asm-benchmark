/* ni_flattening: flattening coefficient for a 1-D hydro sweep
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells numbered -2 .. n+1, so cell i
 * starts at byte offset 56*(i+2).  Fields: 0 rho, 1 u, 2 v, 3 w,
 * 4 p, 5 gamma, 6 e.
 *
 * With r = q + 56*i (i.e. the base of cell i-2) the needed values are
 *   p[i-2]   = [r +  32]
 *   p[i-1]   = [r +  88]
 *   p[i]     = [r + 144]
 *   p[i+1]   = [r + 200]
 *   p[i+2]   = [r + 256]
 *   u[i]     = [r + 120]
 *   u[i+1]   = [r + 176]
 *   gamma[i] = [r + 152]
 */

	.section .rodata
	.align 16
.LCabs:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
	.align 8
.LCone:
	.double 1.0
.LCtiny:
	.double 1e-99
.LC85:
	.double 0.85
.LC10:
	.double 0.10
.LC75:
	.double 0.75
.LC50:
	.double 0.50

	.text
	.globl ni_flattening
	.type ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	vmovsd	.LCone(%rip),  %xmm8		/* 1.0    */
	vmovsd	.LCtiny(%rip), %xmm9		/* 1e-99  */
	vmovsd	.LC85(%rip),   %xmm10		/* 0.85   */
	vmovsd	.LC10(%rip),   %xmm11		/* 0.10   */
	vmovsd	.LC75(%rip),   %xmm12		/* 0.75   */
	vmovsd	.LC50(%rip),   %xmm13		/* 0.50   */
	vxorpd	%xmm14, %xmm14, %xmm14		/* 0.0    */
	vmovapd	.LCabs(%rip),  %xmm15		/* |.| mask */

	movq	%rsi, %rax			/* r = q (base of cell i-2) */
	xorl	%ecx, %ecx			/* i = 0 */

	.align 16
.Lloop:
	/* d1 = |p[i+1] - p[i-1]| */
	vmovsd	200(%rax), %xmm0
	vsubsd	88(%rax), %xmm0, %xmm0
	vandpd	%xmm15, %xmm0, %xmm0

	/* d2 = |p[i+2] - p[i-2]|, clamped from below by 1e-99 */
	vmovsd	256(%rax), %xmm1
	vsubsd	32(%rax), %xmm1, %xmm1
	vandpd	%xmm15, %xmm1, %xmm1
	vmaxsd	%xmm9, %xmm1, %xmm1

	/* b = d1 / max(d2,1e-99) */
	vdivsd	%xmm1, %xmm0, %xmm2

	/* z = d1 / (gamma[i] * p[i]) */
	vmovsd	152(%rax), %xmm3
	vmulsd	144(%rax), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm3

	/* a = max(0, min(1, (0.85 - b) / 0.10)) */
	vsubsd	%xmm2, %xmm10, %xmm2
	vdivsd	%xmm11, %xmm2, %xmm2
	vminsd	%xmm8, %xmm2, %xmm2
	vmaxsd	%xmm14, %xmm2, %xmm2

	/* cand = max(a, min(1, (0.75 - z) / 0.50)) */
	vsubsd	%xmm3, %xmm12, %xmm3
	vdivsd	%xmm13, %xmm3, %xmm3
	vminsd	%xmm8, %xmm3, %xmm3
	vmaxsd	%xmm2, %xmm3, %xmm3

	/* f = (u[i+1] < u[i]) ? cand : 1.0 */
	vmovsd	176(%rax), %xmm4
	vcmpltsd 120(%rax), %xmm4, %xmm4
	vblendvpd %xmm4, %xmm3, %xmm8, %xmm5

	/* flat[i] = min(1, f) */
	vminsd	%xmm8, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%rcx,8)

	addq	$56, %rax
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret
	.size ni_flattening, .-ni_flattening
	.section .note.GNU-stack,"",@progbits
