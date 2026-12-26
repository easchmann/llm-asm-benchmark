	.file	"spark_flattening.S"
	.text
	.globl spark_flattening
	.type spark_flattening, @function

spark_flattening:
# void spark_flattening(long n, const double *q, double *flat)
# System V: rdi = n, rsi = q, rdx = flat
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = n, rsi = q, rdx = flat
	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r12		# r12 = q
	movq	%rdx, %r13		# r13 = flat

	# Outer loop: i from 0 to n-1
	movq	$0, %r14		# r14 = i

outer_loop:
	cmpq	%r15, %r14
	jge	.end_outer

	# m = 1.0
	movsd	.LC_1_0, %xmm1

	# ---------- ii = i-1 ----------
	# Q(ii+1, PRES) = Q(i, PRES): offset = 56*(i+3) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	168(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm5

	# Q(ii-1, PRES) = Q(i-2, PRES): offset = 56*(i+1) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	56(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm6

	subsd	%xmm6, %xmm5		# xmm5 = dp
	movsd	%xmm5, %xmm11
	andpd	.LC_0x7FFFFFFF, %xmm11	# xmm11 = ad

	# Q(ii+2, PRES) = Q(i+1, PRES): offset = 56*(i+4) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	224(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm7

	# Q(ii-2, PRES) = Q(i-3, PRES): offset = 56*i + 32
	movq	%r14, %rax
	imulq	$56, %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm8

	subsd	%xmm8, %xmm7		# xmm7 = dp2
	andpd	.LC_0x7FFFFFFF, %xmm7	# xmm7 = ad2

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_1
	movsd	%xmm7, %xmm9
.Ldenom_s_1:
	# beta = ad / denom
	movsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10		# xmm10 = beta

	# z = ad / (GAMC * PRES)
	# Q(ii, GAMC) = Q(i-1, GAMC): offset = 56*(i+2) + 40
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	112(%rax), %rax
	addq	$40, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii, PRES) = Q(i-1, PRES): offset = 56*(i+2) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	112(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm6
	mulsd	%xmm6, %xmm5		# xmm5 = GAMC * PRES
	divsd	%xmm5, %xmm11		# xmm11 = z

	# f = (0.85 - beta) / 0.10
	movsd	.LC_0_85, %xmm13
	subsd	%xmm10, %xmm13
	movsd	.LC_0_10, %xmm14
	divsd	%xmm14, %xmm13		# xmm13 = f

	# f = min(f, 1.0)
	movsd	.LC_1_0, %xmm14
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_1_1
	movsd	%xmm14, %xmm13
.Lf_le_1_1:
	# f = max(f, 0.0)
	movsd	.LC_0_0, %xmm14
	comisd	%xmm14, %xmm13
	jae	.Lf_ge_0_1
	movsd	%xmm14, %xmm13
.Lf_ge_0_1:

	# Check VELX
	# Q(ii+1, VELX) = Q(i, VELX): offset = 56*(i+3) + 8
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	168(%rax), %rax
	addq	$8, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii-1, VELX) = Q(i-2, VELX): offset = 56*(i+1) + 8
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	56(%rax), %rax
	addq	$8, %rax
	movsd	(%r12, %rax), %xmm6

	comisd	%xmm6, %xmm5
	jae	.Lvelx_ge_1

	# fz = (0.75 - z) / 0.50
	movsd	.LC_0_75, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.LC_0_50, %xmm5
	divsd	%xmm5, %xmm14		# xmm14 = fz

	# fz = min(fz, 1.0)
	movsd	.LC_1_0, %xmm5
	comisd	%xmm5, %xmm14
	jbe	.Lfz_le_1_1
	movsd	%xmm5, %xmm14
.Lfz_le_1_1:
	# f = min(f, fz)
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_fz_1
	movsd	%xmm14, %xmm13
.Lf_le_fz_1:
	jmp	.Ldone_f_1

.Lvelx_ge_1:
	movsd	.LC_1_0, %xmm13
.Ldone_f_1:
	# m = min(m, f)
	comisd	%xmm13, %xmm1
	jbe	.Lm_le_f_1
	movsd	%xmm13, %xmm1
.Lm_le_f_1:

	# ---------- ii = i ----------
	# Q(ii+1, PRES) = Q(i+1, PRES): offset = 56*(i+4) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	224(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii-1, PRES) = Q(i-1, PRES): offset = 56*(i+2) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	112(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11
	andpd	.LC_0x7FFFFFFF, %xmm11

	# Q(ii+2, PRES) = Q(i+2, PRES): offset = 56*(i+5) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	280(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm7
	# Q(ii-2, PRES) = Q(i-2, PRES): offset = 56*(i+1) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	56(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm8
	subsd	%xmm8, %xmm7
	andpd	.LC_0x7FFFFFFF, %xmm7

	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_2
	movsd	%xmm7, %xmm9
.Ldenom_s_2:
	movsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10

	# Q(ii, GAMC) = Q(i, GAMC): offset = 56*(i+3) + 40
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	168(%rax), %rax
	addq	$40, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii, PRES) = Q(i, PRES): offset = 56*(i+3) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	168(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm6
	mulsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm11		# z

	movsd	.LC_0_85, %xmm13
	subsd	%xmm10, %xmm13
	movsd	.LC_0_10, %xmm14
	divsd	%xmm14, %xmm13

	movsd	.LC_1_0, %xmm14
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_1_2
	movsd	%xmm14, %xmm13
.Lf_le_1_2:
	movsd	.LC_0_0, %xmm14
	comisd	%xmm14, %xmm13
	jae	.Lf_ge_0_2
	movsd	%xmm14, %xmm13
.Lf_ge_0_2:

	# Q(ii+1, VELX) = Q(i+1, VELX): offset = 56*(i+4) + 8
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	224(%rax), %rax
	addq	$8, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii-1, VELX) = Q(i-1, VELX): offset = 56*(i+2) + 8
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	112(%rax), %rax
	addq	$8, %rax
	movsd	(%r12, %rax), %xmm6
	comisd	%xmm6, %xmm5
	jae	.Lvelx_ge_2

	movsd	.LC_0_75, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.LC_0_50, %xmm5
	divsd	%xmm5, %xmm14
	movsd	.LC_1_0, %xmm5
	comisd	%xmm5, %xmm14
	jbe	.Lfz_le_1_2
	movsd	%xmm5, %xmm14
.Lfz_le_1_2:
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_fz_2
	movsd	%xmm14, %xmm13
.Lf_le_fz_2:
	jmp	.Ldone_f_2
.Lvelx_ge_2:
	movsd	.LC_1_0, %xmm13
.Ldone_f_2:
	comisd	%xmm13, %xmm1
	jbe	.Lm_le_f_2
	movsd	%xmm13, %xmm1
.Lm_le_f_2:

	# ---------- ii = i+1 ----------
	# Q(ii+1, PRES) = Q(i+2, PRES): offset = 56*(i+5) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	280(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii-1, PRES) = Q(i, PRES): offset = 56*(i+3) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	168(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11
	andpd	.LC_0x7FFFFFFF, %xmm11

	# Q(ii+2, PRES) = Q(i+3, PRES): offset = 56*(i+6) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	336(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm7
	# Q(ii-2, PRES) = Q(i-1, PRES): offset = 56*(i+2) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	112(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm8
	subsd	%xmm8, %xmm7
	andpd	.LC_0x7FFFFFFF, %xmm7

	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_3
	movsd	%xmm7, %xmm9
.Ldenom_s_3:
	movsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10

	# Q(ii, GAMC) = Q(i+1, GAMC): offset = 56*(i+4) + 40
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	224(%rax), %rax
	addq	$40, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii, PRES) = Q(i+1, PRES): offset = 56*(i+4) + 32
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	224(%rax), %rax
	addq	$32, %rax
	movsd	(%r12, %rax), %xmm6
	mulsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm11		# z

	movsd	.LC_0_85, %xmm13
	subsd	%xmm10, %xmm13
	movsd	.LC_0_10, %xmm14
	divsd	%xmm14, %xmm13

	movsd	.LC_1_0, %xmm14
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_1_3
	movsd	%xmm14, %xmm13
.Lf_le_1_3:
	movsd	.LC_0_0, %xmm14
	comisd	%xmm14, %xmm13
	jae	.Lf_ge_0_3
	movsd	%xmm14, %xmm13
.Lf_ge_0_3:

	# Q(ii+1, VELX) = Q(i+2, VELX): offset = 56*(i+5) + 8
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	280(%rax), %rax
	addq	$8, %rax
	movsd	(%r12, %rax), %xmm5
	# Q(ii-1, VELX) = Q(i, VELX): offset = 56*(i+3) + 8
	movq	%r14, %rax
	imulq	$56, %rax
	leaq	168(%rax), %rax
	addq	$8, %rax
	movsd	(%r12, %rax), %xmm6
	comisd	%xmm6, %xmm5
	jae	.Lvelx_ge_3

	movsd	.LC_0_75, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.LC_0_50, %xmm5
	divsd	%xmm5, %xmm14
	movsd	.LC_1_0, %xmm5
	comisd	%xmm5, %xmm14
	jbe	.Lfz_le_1_3
	movsd	%xmm5, %xmm14
.Lfz_le_1_3:
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_fz_3
	movsd	%xmm14, %xmm13
.Lf_le_fz_3:
	jmp	.Ldone_f_3
.Lvelx_ge_3:
	movsd	.LC_1_0, %xmm13
.Ldone_f_3:
	comisd	%xmm13, %xmm1
	jbe	.Lm_le_f_3
	movsd	%xmm13, %xmm1
.Lm_le_f_3:

	# Store m to flat[i]
	movq	%r14, %rax
	salq	$3, %rax		# rax = 8*i
	movsd	%xmm1, (%r13, %rax)

	addq	$1, %r14
	jmp	outer_loop

.end_outer:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_flattening, .-spark_flattening

	.section .rodata
	.align 8
.LC_1e99:
	.long	0x7fffff
	.long	0x3e43	# approx 1e-99 (not exact, but close enough for this purpose)
.LC_1_0:
	.long	0
	.long	2047
.LC_0_85:
	.long	0
	.long	2039
.LC_0_75:
	.long	0
	.long	2031
.LC_0_25:
	.long	0
	.long	2007
.LC_0_0:
	.long	0
	.long	0
.LC_0x7FFFFFFF:
	.long	-2147483648
	.long	-2147483648
.LC_0_10:
	.long	0
	.long	2001
.LC_0_50:
	.long	0
	.long	2007

	.section .note.GNU-stack,"",@progbits
