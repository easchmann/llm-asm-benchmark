	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Layout: cell j (-1..n) starts at q + 56*(j+1) bytes;
#   rho=+0, u=+8, v=+16, w=+24, p=+32, gamma=+40, e=+48.

spark_shockdetect:
	pushq	%rbp
	movq	%rsp, %rbp

	# Allocate (n+2) doubles on the stack for the sound speeds.
	leaq	16(,%rdi,8), %rax	# 8*(n+2) bytes
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %r8		# r8 = &c[-1] .. &c[n]

	# ---- Pass 1: c[j] = sqrt(gamma*p / max(rho,tiny)) for j = -1..n ----
	leaq	2(%rdi), %r9		# n+2 cells
	movq	%rsi, %r10		# points at current cell
	xorl	%ecx, %ecx
.Lfill:
	vmovsd	(%r10), %xmm1		# rho
	vmovsd	32(%r10), %xmm2		# p
	vmovsd	40(%r10), %xmm3		# gamma
	vmaxsd	%xmm0, %xmm1, %xmm1	# denom = max(rho, tiny)
	vmulsd	%xmm2, %xmm3, %xmm3	# gamma*p
	vdivsd	%xmm1, %xmm3, %xmm3	# gamma*p/denom
	vsqrtsd	%xmm3, %xmm3, %xmm3	# c
	vmovsd	%xmm3, (%r8,%rcx,8)
	addq	$56, %r10
	incq	%rcx
	cmpq	%r9, %rcx
	jb	.Lfill

	# ---- Pass 2: shock detection ----
	vmovsd	.LC_half(%rip), %xmm4		# 0.5
	vmovsd	.LC_neg_tenth(%rip), %xmm5	# -0.1
	movq	%rsi, %r10		# r10 = q + 56*i (cell i-1)
	xorl	%ecx, %ecx		# i = 0
.Lscan:
	vmovsd	32(%r10), %xmm6		# p[i-1]
	vmovsd	88(%r10), %xmm7		# p[i]
	vmovsd	144(%r10), %xmm8	# p[i+1]
	vmovsd	8(%r10), %xmm9		# u[i-1]
	vmovsd	120(%r10), %xmm10	# u[i+1]

	vsubsd	%xmm6, %xmm8, %xmm3	# p[i+1] - p[i-1]
	vmulsd	%xmm4, %xmm3, %xmm3	# 0.5 * (...)
	vandpd	.LC_absmask(%rip), %xmm3, %xmm3	# grad = |...|

	vsubsd	%xmm9, %xmm10, %xmm2	# u[i+1] - u[i-1]
	vmulsd	%xmm4, %xmm2, %xmm2	# div = 0.5 * (...)

	vminsd	%xmm7, %xmm6, %xmm6
	vminsd	%xmm8, %xmm6, %xmm6	# pmin
	vmulsd	%xmm4, %xmm6, %xmm14	# 0.5*pmin
	vcmplesd	%xmm3, %xmm14, %xmm14	# mask1 = (0.5*pmin <= grad)

	vmovsd	(%r8,%rcx,8), %xmm11	# c[i-1]
	vmovsd	8(%r8,%rcx,8), %xmm12	# c[i]
	vmovsd	16(%r8,%rcx,8), %xmm13	# c[i+1]
	vminsd	%xmm12, %xmm11, %xmm11
	vminsd	%xmm13, %xmm11, %xmm11	# cmin
	vmulsd	%xmm5, %xmm11, %xmm15	# -(0.1*cmin) == (-0.1)*cmin
	vcmplesd	%xmm15, %xmm2, %xmm2	# mask2 = (div <= -(0.1*cmin))

	vandpd	%xmm14, %xmm2, %xmm2	# both conditions
	vmovq	%xmm2, %rax
	andq	$1, %rax		# 0 or 1
	movq	%rax, (%rdx,%rcx,8)	# shock[i]

	addq	$56, %r10
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscan

	leave
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata.cst8, "aM", @progbits, 8
	.align	8
.LC_half:
	.double	0.5
	.align	8
.LC_neg_tenth:
	.double	-0.1

	.section	.rodata.cst16, "aM", @progbits, 16
	.align	16
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack, "", @progbits
