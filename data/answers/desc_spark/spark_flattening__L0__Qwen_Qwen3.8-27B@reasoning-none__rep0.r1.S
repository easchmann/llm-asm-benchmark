	.section .rodata
	.align 8
.LLzero:
	.long 0
	.long 5268669562714818560
.LLone:
	.long 1073741824
	.long 5268669562714818560
.LLtiny:
	.long 1065353216
	.long 5268669562714818560
.LL085:
	.long 1073741824
	.long 5268669562714818560
.LL010:
	.long 1073741824
	.long 5268669562714818560
.LL075:
	.long 1073741824
	.long 5268669562714818560
.LL050:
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
	subq	$48, %rsp

	# Save constants
	movsd	.LLone(%rip), %xmm0
	movsd	.LLtiny(%rip), %xmm1
	movsd	.LL085(%rip), %xmm2
	movsd	.LL010(%rip), %xmm3
	movsd	.LL075(%rip), %xmm4
	movsd	.LL050(%rip), %xmm5
	movsd	.LLzero(%rip), %xmm6

	# Arguments: n in %rdi, q in %rsi, flat in %rdx
	movq	%rdi, %r14
	movq	%rsi, %r13
	movq	%rdx, %r12

	movq	%r14, %rcx

.Louter:
	testq	%rcx, %rcx
	jle	.Ldone

	movsd	.LLone(%rip), %xmm7  # m = 1.0

	# Inner loop: ii from i-1 to i+1
	# rbx = ii - 1 (so Q(ii-1) uses rbx*7 + 21)
	# Actually let's use a different approach:
	# Let k = ii - 1, so k ranges from i-2 to i
	# Q(k+2, v) = q + 8*(7*(k+2) + v) where k+2 = ii, so cell index in q is (k+2+3) = k+5
	# Wait, let me re-derive:
	# Q(i, v) = q[7*(i+3) + v]
	# For cell ii, Q(ii, v) = q[7*(ii+3) + v]
	# Let's iterate ii from i-1 to i+1
	# For each ii, we need:
	#   Q(ii+1, PRES) = q[7*(ii+1+3) + 4] = q[7*(ii+4) + 4]
	#   Q(ii-1, PRES) = q[7*(ii-1+3) + 4] = q[7*(ii+2) + 4]
	#   Q(ii+2, PRES) = q[7*(ii+2+3) + 4] = q[7*(ii+5) + 4]
	#   Q(ii-2, PRES) = q[7*(ii-2+3) + 4] = q[7*(ii+1) + 4]
	#   Q(ii, GAMC) = q[7*(ii+3) + 5]
	#   Q(ii, PRES) = q[7*(ii+3) + 4]
	#   Q(ii+1, VELX) = q[7*(ii+4) + 1]
	#   Q(ii-1, VELX) = q[7*(ii+2) + 1]

	# Let's use a loop counter. ii goes from i-1 to i+1 (3 iterations)
	# Use %r11 as ii, starting at i-1

	movq	%rcx, %r11
	decq	%r11  # ii = i - 1
	movq	%rcx, %r10
	addq	$1, %r10  # end = i + 1

.Linner:
	# Compute ii*7
	movq	%r11, %rbx
	imulq	$7, %rbx
	addq	$21, %rbx  # rbx = (ii+3)*7

	# Q(ii+1, PRES): cell index = ii+1+3 = ii+4, offset = 7*(ii+4)+4
	leaq	4(%rbx), %r8
	addq	$7, %r8  # 7*(ii+3) + 7 + 4 = 7*(ii+4) + 4
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm8  # Q(ii+1, PRES)

	# Q(ii-1, PRES): cell index = ii-1+3 = ii+2, offset = 7*(ii+2)+4
	leaq	-10(%rbx), %r8  # 7*(ii+3) - 7 - 4 = 7*(ii+2) + 4
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm9  # Q(ii-1, PRES)

	# dp = Q(ii+1, PRES) - Q(ii-1, PRES)
	subsd	%xmm9, %xmm8

	# Q(ii+2, PRES): cell index = ii+2+3 = ii+5, offset = 7*(ii+5)+4
	leaq	11(%rbx), %r8  # 7*(ii+3) + 14 + 4 = 7*(ii+5) + 4
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm10  # Q(ii+2, PRES)

	# Q(ii-2, PRES): cell index = ii-2+3 = ii+1, offset = 7*(ii+1)+4
	leaq	-17(%rbx), %r8  # 7*(ii+3) - 14 - 4 = 7*(ii+1) + 4
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm11  # Q(ii-2, PRES)

	# dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
	subsd	%xmm11, %xmm10

	# ad = |dp|
	movsd	%xmm8, %xmm12
	comisd	.LLzero(%rip), %xmm8
	js	.Lneg_ad
	movsd	%xmm8, %xmm12
	jmp	.Lad_done
.Lneg_ad:
	subsd	%xmm8, .LLzero(%rip)
	movsd	.LLzero(%rip), %xmm12
.Lad_done:
	# Fix: we clobbered LLzero, reload it
	movsd	.LLzero(%rip), %xmm6

	# Save ad
	movsd	%xmm12, %xmm13

	# ad2 = |dp2|
	movsd	%xmm10, %xmm14
	comisd	.LLzero(%rip), %xmm10
	js	.Lneg_ad2
	movsd	%xmm10, %xmm14
	jmp	.Lad2_done
.Lneg_ad2:
	subsd	%xmm10, .LLzero(%rip)
	movsd	.LLzero(%rip), %xmm14
.Lad2_done:
	movsd	.LLzero(%rip), %xmm6

	# denom = ad2 > 1e-99 ? ad2 : 1e-99
	comisd	.LLtiny(%rip), %xmm14
	jbe	.Luse_tiny
	movsd	%xmm14, %xmm15
	jmp	.Ldenom_done
.Luse_tiny:
	movsd	.LLtiny(%rip), %xmm15
.Ldenom_done:

	# beta = ad / denom
	movsd	%xmm13, %xmm12
	divsd	%xmm15, %xmm12

	# Q(ii, GAMC): cell index = ii+3, offset = 7*(ii+3)+5
	leaq	5(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm0  # Q(ii, GAMC)

	# Q(ii, PRES): cell index = ii+3, offset = 7*(ii+3)+4
	leaq	4(%rbx), %r8
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm1  # Q(ii, PRES)

	# z = ad / (Q(ii, GAMC) * Q(ii, PRES))
	mulsd	%xmm1, %xmm0
	movsd	%xmm13, %xmm12
	divsd	%xmm0, %xmm12

	# f = (0.85 - beta) / 0.10
	movsd	.LL085(%rip), %xmm8
	subsd	%xmm12, %xmm8
	movsd	.LL010(%rip), %xmm9
	divsd	%xmm9, %xmm8

	# f = min(f, 1.0)
	comisd	.LLone(%rip), %xmm8
	jbe	.Lf_ok
	movsd	.LLone(%rip), %xmm8
.Lf_ok:

	# f = max(f, 0.0)
	comisd	.LLzero(%rip), %xmm8
	jae	.Lf_ok2
	movsd	.LLzero(%rip), %xmm8
.Lf_ok2:

	# Check VELX condition
	# Q(ii+1, VELX): cell index = ii+4, offset = 7*(ii+4)+1
	leaq	8(%rbx), %r8  # 7*(ii+3) + 7 + 1
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm9

	# Q(ii-1, VELX): cell index = ii+2, offset = 7*(ii+2)+1
	leaq	-6(%rbx), %r8  # 7*(ii+3) - 7 + 1
	shlq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm10

	comisd	%xmm10, %xmm9
	jge	.Lf_one

	# fz = (0.75 - z) / 0.50
	movsd	.LL075(%rip), %xmm9
	subsd	%xmm12, %xmm9
	movsd	.LL050(%rip), %xmm10
	divsd	%xmm10, %xmm9

	# fz = min(fz, 1.0)
	comisd	.LLone(%rip), %xmm9
	jbe	.Lfz_ok
	movsd	.LLone(%rip), %xmm9
.Lfz_ok:

	# f = min(f, fz)
	comisd	%xmm9, %xmm8
	jbe	.Lm_update
	movsd	%xmm9, %xmm8
	jmp	.Lm_update
.Lf_one:
	movsd	.LLone(%rip), %xmm8

.Lm_update:
	# m = min(m, f)
	comisd	%xmm8, %xmm7
	jbe	.Lm_ok
	movsd	%xmm8, %xmm7
.Lm_ok:

	incq	%r11
	cmpq	%r10, %r11
	jne	.Linner

	# Store result
	movsd	%xmm7, (%r12,%rcx,8)
	decq	%rcx
	jmp	.Louter

.Ldone:
	addq	$48, %rsp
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
