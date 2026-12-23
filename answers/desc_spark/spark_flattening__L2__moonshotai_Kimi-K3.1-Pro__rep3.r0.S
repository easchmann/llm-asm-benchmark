/* Compute f_j for the cell whose j-2 cell starts at %r8.
   The result is returned in %xmm0. */
.macro COMPUTE_F
	vmovsd	64(%r8), %xmm0		/* u_{j-1} */
	vcomisd	176(%r8), %xmm0		/* compare with u_{j+1} */
	jbe	.Lspark_use_one\@	/* not compressing (or unordered) */

	/* Delta p_j = abs(p_{j+1} - p_{j-1}). */
	vmovsd	200(%r8), %xmm0
	vsubsd	88(%r8), %xmm0, %xmm0
	vandpd	%xmm15, %xmm0, %xmm0
	vmovapd	%xmm0, %xmm2		/* preserve Delta p_j for Z_j */

	/* b_j = Delta p_j / max(eta, abs(p_{j+2} - p_{j-2})). */
	vmovsd	256(%r8), %xmm1
	vsubsd	32(%r8), %xmm1, %xmm1
	vandpd	%xmm15, %xmm1, %xmm1
	vmaxsd	.LC_eta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm0

	/* a_j = max(0, min(1, (0.85 - b_j)/(0.85 - 0.75))). */
	vmovsd	.LC_085(%rip), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vdivsd	%xmm12, %xmm1, %xmm1
	vminsd	.LC_one(%rip), %xmm1, %xmm1
	vxorpd	%xmm0, %xmm0, %xmm0
	vmaxsd	%xmm0, %xmm1, %xmm7	/* %xmm7 = a_j */

	/* Z_j = Delta p_j / (gamma_j * p_j). */
	vmovsd	144(%r8), %xmm0
	vmulsd	152(%r8), %xmm0, %xmm0
	vdivsd	%xmm0, %xmm2, %xmm2

	/* f_j = max(a_j, min(1, (0.75 - Z_j)/(0.75 - 0.25))). */
	vmovsd	.LC_075(%rip), %xmm0
	vsubsd	%xmm2, %xmm0, %xmm0
	vdivsd	.LC_05(%rip), %xmm0, %xmm0
	vminsd	.LC_one(%rip), %xmm0, %xmm0
	vmaxsd	%xmm0, %xmm7, %xmm0
	jmp	.Lspark_f_done\@

.Lspark_use_one\@:
	vmovsd	.LC_one(%rip), %xmm0
.Lspark_f_done\@:
.endm

	.text
	.p2align 4
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	/* Absolute-value mask and the constant denominator 0.85 - 0.75. */
	vmovapd	.LC_abs_mask(%rip), %xmm15
	vmovsd	.LC_085(%rip), %xmm12
	vsubsd	.LC_075(%rip), %xmm12, %xmm12

	/* f_{-1}, with r8 pointing at cell -3 == j-2. */
	movq	%rsi, %r8
	COMPUTE_F
	vmovapd	%xmm0, %xmm13

	/* f_0. */
	addq	$56, %r8
	COMPUTE_F
	vmovapd	%xmm0, %xmm14

	/* Each iteration computes f_{i+1}, emits flat[i], and slides
	   the two preceding coefficients forward. */
	addq	$56, %r8
	.p2align 4
.Lspark_loop:
	COMPUTE_F

	vmovapd	%xmm13, %xmm1
	vminsd	%xmm14, %xmm1, %xmm1
	vminsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

	vmovapd	%xmm14, %xmm13
	vmovapd	%xmm0, %xmm14

	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jne	.Lspark_loop

	vzeroupper
	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.p2align 4
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.LC_eta:
	.double	1e-99
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_05:
	.double	0.5
.LC_one:
	.double	1.0

	.section .note.GNU-stack,"",@progbits
