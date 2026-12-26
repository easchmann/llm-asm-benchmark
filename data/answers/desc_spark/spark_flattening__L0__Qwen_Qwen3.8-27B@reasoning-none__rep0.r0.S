	.section .rodata
.LLC_zero:
	.long 0
	.long 5268669562714818560
.LLC_one:
	.long 1073741824
	.long 5268669562714818560
.LLC_tiny:
	.long 1065353216
	.long 5268669562714818560
.LLC_085:
	.long 1073741824
	.long 5268669562714818560
.LLC_010:
	.long 1073741824
	.long 5268669562714818560
.LLC_075:
	.long 1073741824
	.long 5268669562714818560
.LLC_050:
	.long 1073741824
	.long 5268669562714818560

	.section .text
	.globl spark_flattening
	.type spark_flattening, @function

spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rbx
	subq	$16, %rsp
	.align 16

	movq	%rdi, %r14
	movq	%rsi, %r13
	movq	%rdx, %r12

	movsd	.LLC_one(%rip), %xmm0
	movsd	.LLC_tiny(%rip), %xmm1
	movsd	.LLC_085(%rip), %xmm2
	movsd	.LLC_010(%rip), %xmm3
	movsd	.LLC_075(%rip), %xmm4
	movsd	.LLC_050(%rip), %xmm5
	movsd	.LLC_zero(%rip), %xmm6

	movq	%r14, %rcx

.Louter:
	testq	%rcx, %rcx
	jle	.Ldone

	movsd	%xmm0, %xmm7

	movq	%rcx, %rax
	movq	%rax, %rdi
	subq	$1, %rdi
	leaq	1(%rax), %rsi

.Linner:
	movq	%rdi, %rbx
	imulq	$7, %rbx

	leaq	32(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm8

	leaq	18(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm9

	subsd	%xmm9, %xmm8

	leaq	39(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm10

	leaq	11(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm11

	subsd	%xmm11, %xmm10

	# ad = |dp|
	movsd	%xmm8, %xmm12
	comisd	%xmm6, %xmm8
	js	.Lneg_ad
	movsd	%xmm8, %xmm12
	jmp	.Lad_done
.Lneg_ad:
	subsd	%xmm8, %xmm6
	movsd	%xmm6, %xmm12
.Lad_done:

	# Save ad
	movsd	%xmm12, %xmm13

	# ad2 = |dp2|
	movsd	%xmm10, %xmm14
	comisd	%xmm6, %xmm10
	js	.Lneg_ad2
	movsd	%xmm10, %xmm14
	jmp	.Lad2_done
.Lneg_ad2:
	subsd	%xmm10, %xmm6
	movsd	%xmm6, %xmm14
.Lad2_done:

	# denom = ad2 > 1e-99 ? ad2 : 1e-99
	comisd	%xmm1, %xmm14
	jbe	.Luse_tiny
	movsd	%xmm14, %xmm15
	jmp	.Ldenom_done
.Luse_tiny:
	movsd	%xmm1, %xmm15
.Ldenom_done:

	# beta = ad / denom
	movsd	%xmm13, %xmm12
	divsd	%xmm15, %xmm12

	# z = ad / (Q(ii, GAMC) * Q(ii, PRES))
	leaq	26(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm0

	leaq	25(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm1

	mulsd	%xmm1, %xmm0
	movsd	%xmm13, %xmm12
	divsd	%xmm0, %xmm12

	# f = (0.85 - beta) / 0.10
	movsd	%xmm2, %xmm8
	subsd	%xmm12, %xmm8
	movsd	%xmm3, %xmm9
	divsd	%xmm9, %xmm8

	# f = min(f, 1.0)
	comisd	%xmm0, %xmm8
	jbe	.Lf_ok
	movsd	%xmm0, %xmm8
.Lf_ok:

	# f = max(f, 0.0)
	comisd	%xmm6, %xmm8
	jae	.Lf_ok2
	movsd	%xmm6, %xmm8
.Lf_ok2:

	# Check VELX condition
	# Q(ii+1, VELX) = q + 8*(7*ii+29)
	# Q(ii-1, VELX) = q + 8*(7*ii+15)
	leaq	29(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm9

	leaq	15(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm10

	comisd	%xmm10, %xmm9
	jge	.Lf_one

	# fz = (0.75 - z) / 0.50
	movsd	%xmm4, %xmm9
	subsd	%xmm12, %xmm9
	movsd	%xmm5, %xmm10
	divsd	%xmm10, %xmm9

	# fz = min(fz, 1.0)
	comisd	%xmm0, %xmm9
	jbe	.Lfz_ok
	movsd	%xmm0, %xmm9
.Lfz_ok:

	# f = min(f, fz)
	comisd	%xmm9, %xmm8
	jbe	.Lm_update
	movsd	%xmm9, %xmm8
	jmp	.Lm_update
.Lf_one:
	movsd	%xmm0, %xmm8

.Lm_update:
	# m = min(m, f)
	comisd	%xmm8, %xmm7
	jbe	.Lm_ok
	movsd	%xmm8, %xmm7
.Lm_ok:

	addq	$1, %rdi
	cmpq	%rsi, %rdi
	jne	.Linner

	movsd	%xmm7, (%r12,%rcx,8)
	decq	%rcx
	jmp	.Louter

.Ldone:
	addq	$16, %rsp
	popq	%rbx
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size spark_flattening, .-spark_flattening
