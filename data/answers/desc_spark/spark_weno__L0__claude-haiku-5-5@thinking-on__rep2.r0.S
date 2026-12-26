/*
 * spark_weno: WENO-style reconstruction, scalar SSE2, AT&T syntax.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * Arguments:  rdi = n, rsi = q, rdx = flat, xmm0 = smalldens,
 *             xmm1 = smallpres, rcx = qm, r8 = qp
 *
 * Register use:
 *   rbx  : cell counter i
 *   r10  : address of cell i inside q (q + 7*(i+2)*8)
 *   r12  : byte offset of variable v (0, 8, ..., 48)
 *   rdx  : address of flat[i]
 *   r8   : address of qp[7*i]
 *   rcx  : address of qm[7*i]
 *   xmm0..xmm4 : s0..s4 (stencil)
 *   xmm8..xmm10: b1, b2, b3
 */

	.text
	.globl spark_weno
	.type spark_weno, @function

spark_weno:
	pushq	%rbx
	pushq	%r12
	subq	$40, %rsp			# scratch: 0=up, 8=smalldens, 16=smallpres, 24=f, 32=1-f

	movsd	%xmm0, 8(%rsp)
	movsd	%xmm1, 16(%rsp)

	leaq	112(%rsi), %r10		# cell 0 of q is at index 2 -> 2*56 bytes
	xorl	%ebx, %ebx
	testq	%rdi, %rdi
	jle	.Ldone

.Lloop_i:
	# f = flat[i], omf = 1 - f
	movsd	(%rdx), %xmm14
	movsd	%xmm14, 24(%rsp)
	movsd	ONE(%rip), %xmm15
	subsd	%xmm14, %xmm15
	movsd	%xmm15, 32(%rsp)

	xorl	%r12d, %r12d

.Lloop_v:
	# stencil s0..s4
	movsd	-112(%r10,%r12), %xmm0
	movsd	-56(%r10,%r12), %xmm1
	movsd	(%r10,%r12), %xmm2
	movsd	56(%r10,%r12), %xmm3
	movsd	112(%r10,%r12), %xmm4

	# ---- b1 = 13/12*(t*t) + 0.25*(u*u), t = s0-2s1+s2, u = s0-4s1+3s2
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5			# 2*s1
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6			# s0 - 2*s1
	addsd	%xmm2, %xmm6			# t
	movapd	%xmm1, %xmm7
	mulsd	C4(%rip), %xmm7			# 4*s1
	movapd	%xmm0, %xmm5
	subsd	%xmm7, %xmm5			# s0 - 4*s1
	movapd	%xmm2, %xmm7
	mulsd	C3(%rip), %xmm7			# 3*s2
	addsd	%xmm7, %xmm5			# u
	mulsd	%xmm6, %xmm6
	mulsd	C1312(%rip), %xmm6
	mulsd	%xmm5, %xmm5
	mulsd	C025(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movapd	%xmm6, %xmm8			# b1

	# ---- b2 = 13/12*(t*t) + 0.25*(u*u), t = s1-2s2+s3, u = s1-s3
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5			# 2*s2
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6			# s1 - 2*s2
	addsd	%xmm3, %xmm6			# t
	movapd	%xmm1, %xmm5
	subsd	%xmm3, %xmm5			# u
	mulsd	%xmm6, %xmm6
	mulsd	C1312(%rip), %xmm6
	mulsd	%xmm5, %xmm5
	mulsd	C025(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movapd	%xmm6, %xmm9			# b2

	# ---- b3 = 13/12*(t*t) + 0.25*(u*u), t = s2-2s3+s4, u = 3s2-4s3+s4
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5			# 2*s3
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6			# s2 - 2*s3
	addsd	%xmm4, %xmm6			# t
	movapd	%xmm2, %xmm5
	mulsd	C3(%rip), %xmm5			# 3*s2
	movapd	%xmm3, %xmm7
	mulsd	C4(%rip), %xmm7			# 4*s3
	subsd	%xmm7, %xmm5			# 3*s2 - 4*s3
	addsd	%xmm4, %xmm5			# u
	mulsd	%xmm6, %xmm6
	mulsd	C1312(%rip), %xmm6
	mulsd	%xmm5, %xmm5
	mulsd	C025(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movapd	%xmm6, %xmm10			# b3

	# ---- tau = |b1 - b3|  (xmm11)
	movapd	%xmm8, %xmm11
	subsd	%xmm10, %xmm11
	movq	%xmm11, %rax
	btrq	$63, %rax
	movq	%rax, %xmm11

	# b1 = 1 + tau/(b1+1e-36)
	movapd	%xmm8, %xmm12
	addsd	CEPS(%rip), %xmm12
	movapd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	ONE(%rip), %xmm13
	movapd	%xmm13, %xmm8

	# b2 = 1 + tau/(b2+1e-36)
	movapd	%xmm9, %xmm12
	addsd	CEPS(%rip), %xmm12
	movapd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	ONE(%rip), %xmm13
	movapd	%xmm13, %xmm9

	# b3 = 1 + tau/(b3+1e-36)
	movapd	%xmm10, %xmm12
	addsd	CEPS(%rip), %xmm12
	movapd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	ONE(%rip), %xmm13
	movapd	%xmm13, %xmm10

	# ---- up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3, inv = 1/((a1+a2)+a3)
	movapd	%xmm8, %xmm11
	mulsd	C01(%rip), %xmm11		# a1
	movapd	%xmm9, %xmm12
	mulsd	C06(%rip), %xmm12		# a2
	movapd	%xmm10, %xmm13
	mulsd	C03(%rip), %xmm13		# a3
	movapd	%xmm11, %xmm14
	addsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	movsd	ONE(%rip), %xmm15
	divsd	%xmm14, %xmm15			# inv

	# T1 = (inv*a1) * ((2/6)s0 + (-7/6)s1 + (11/6)s2)
	movapd	%xmm15, %xmm6
	mulsd	%xmm11, %xmm6
	movapd	%xmm0, %xmm7
	mulsd	K26(%rip), %xmm7
	movapd	%xmm1, %xmm14
	mulsd	Km76(%rip), %xmm14
	addsd	%xmm14, %xmm7
	movapd	%xmm2, %xmm14
	mulsd	K116(%rip), %xmm14
	addsd	%xmm14, %xmm7
	mulsd	%xmm6, %xmm7
	movapd	%xmm7, %xmm5			# acc = T1

	# T2 = (inv*a2) * ((-1/6)s1 + (5/6)s2 + (2/6)s3)
	movapd	%xmm15, %xmm6
	mulsd	%xmm12, %xmm6
	movapd	%xmm1, %xmm7
	mulsd	Km16(%rip), %xmm7
	movapd	%xmm2, %xmm14
	mulsd	K56(%rip), %xmm14
	addsd	%xmm14, %xmm7
	movapd	%xmm3, %xmm14
	mulsd	K26(%rip), %xmm14
	addsd	%xmm14, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm5

	# T3 = (inv*a3) * ((2/6)s2 + (5/6)s3 + (-1/6)s4)
	movapd	%xmm15, %xmm6
	mulsd	%xmm13, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	K26(%rip), %xmm7
	movapd	%xmm3, %xmm14
	mulsd	K56(%rip), %xmm14
	addsd	%xmm14, %xmm7
	movapd	%xmm4, %xmm14
	mulsd	Km16(%rip), %xmm14
	addsd	%xmm14, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm5

	# up = f*up_raw + (1-f)*s2
	movsd	24(%rsp), %xmm6
	mulsd	%xmm5, %xmm6
	movsd	32(%rsp), %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 0(%rsp)			# save up

	# ---- um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3, inv = 1/((a1+a2)+a3)
	movapd	%xmm8, %xmm11
	mulsd	C03(%rip), %xmm11
	movapd	%xmm9, %xmm12
	mulsd	C06(%rip), %xmm12
	movapd	%xmm10, %xmm13
	mulsd	C01(%rip), %xmm13
	movapd	%xmm11, %xmm14
	addsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	movsd	ONE(%rip), %xmm15
	divsd	%xmm14, %xmm15

	# T1' = (inv*a1) * ((-1/6)s0 + (5/6)s1 + (2/6)s2)
	movapd	%xmm15, %xmm6
	mulsd	%xmm11, %xmm6
	movapd	%xmm0, %xmm7
	mulsd	Km16(%rip), %xmm7
	movapd	%xmm1, %xmm14
	mulsd	K56(%rip), %xmm14
	addsd	%xmm14, %xmm7
	movapd	%xmm2, %xmm14
	mulsd	K26(%rip), %xmm14
	addsd	%xmm14, %xmm7
	mulsd	%xmm6, %xmm7
	movapd	%xmm7, %xmm5

	# T2' = (inv*a2) * ((2/6)s1 + (5/6)s2 + (-1/6)s3)
	movapd	%xmm15, %xmm6
	mulsd	%xmm12, %xmm6
	movapd	%xmm1, %xmm7
	mulsd	K26(%rip), %xmm7
	movapd	%xmm2, %xmm14
	mulsd	K56(%rip), %xmm14
	addsd	%xmm14, %xmm7
	movapd	%xmm3, %xmm14
	mulsd	Km16(%rip), %xmm14
	addsd	%xmm14, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm5

	# T3' = (inv*a3) * ((11/6)s2 + (-7/6)s3 + (2/6)s4)
	movapd	%xmm15, %xmm6
	mulsd	%xmm13, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	K116(%rip), %xmm7
	movapd	%xmm3, %xmm14
	mulsd	Km76(%rip), %xmm14
	addsd	%xmm14, %xmm7
	movapd	%xmm4, %xmm14
	mulsd	K26(%rip), %xmm14
	addsd	%xmm14, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm5

	# um = f*um_raw + (1-f)*s2
	movsd	24(%rsp), %xmm6
	mulsd	%xmm5, %xmm6
	movsd	32(%rsp), %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm5			# um

	# ---- if ((up - s2) * (s2 - um) <= 0) up = um = s2
	movsd	0(%rsp), %xmm6			# up
	movapd	%xmm6, %xmm7
	subsd	%xmm2, %xmm7			# up - s2
	movapd	%xmm2, %xmm14
	subsd	%xmm5, %xmm14			# s2 - um
	mulsd	%xmm14, %xmm7			# product
	xorpd	%xmm15, %xmm15
	cmplesd	%xmm15, %xmm7			# product <= 0 (ordered)
	movq	%xmm7, %rax
	testq	%rax, %rax
	jz	1f
	movapd	%xmm2, %xmm6
	movapd	%xmm2, %xmm5
1:
	# store qp[7i+v] = up, qm[7i+v] = um
	movsd	%xmm6, (%r8,%r12)
	movsd	%xmm5, (%rcx,%r12)

	addq	$8, %r12
	cmpq	$56, %r12
	jne	.Lloop_v

	# ---- density and pressure floors (qp then qm)
	CLAMP	%r8, 0, 8
	CLAMP	%r8, 32, 16
	CLAMP	%rcx, 0, 8
	CLAMP	%rcx, 32, 16

	addq	$8, %rdx
	addq	$56, %r10
	addq	$56, %r8
	addq	$56, %rcx
	incq	%rbx
	cmpq	%rdi, %rbx
	jne	.Lloop_i

.Ldone:
	addq	$40, %rsp
	popq	%r12
	popq	%rbx
	ret

	.size spark_weno, .-spark_weno

/*
 * CLAMP ptr, off, sv:  if (ptr[off] < sv) ptr[off] = sv;
 * Uses xmm0, xmm1. NaN compares false, matching C semantics.
 */
	.macro CLAMP ptr, off, sv
	movsd	\off(\ptr), %xmm0
	movsd	\sv(%rsp), %xmm1
	ucomisd	%xmm0, %xmm1			# flags from smalldens - x
	jbe	1f
	movsd	%xmm1, \off(\ptr)
1:
	.endm

	.section .rodata
	.align 8
ONE:	.double 1.0
C025:	.double 0.25
C3:	.double 3.0
C4:	.double 4.0
C1312:	.double 1.0833333333333333	# 13/12
CEPS:	.double 1e-36
C01:	.double 0.1
C03:	.double 0.3
C06:	.double 0.6
K26:	.double 0.3333333333333333	# 2/6
Km16:	.double -0.16666666666666666	# -1/6
K56:	.double 0.83333333333333337	# 5/6
K116:	.double 1.8333333333333333	# 11/6
Km76:	.double -1.1666666666666667	# -7/6

	.section .note.GNU-stack,"",@progbits
