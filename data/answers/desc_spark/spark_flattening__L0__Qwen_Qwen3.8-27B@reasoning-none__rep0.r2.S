	.section .rodata
	.align 8
.LLzero:
	.long 0
	.long 0
.LLone:
	.long 0
	.long 1073741824
.LLtiny:
	.long 1065353216
	.long 5268669562714818560
.LL085:
	.long 1067655104
	.long 1073741824
.LL010:
	.long 1063710080
	.long 1073741824
.LL075:
	.long 0
	.long 1073741824
.LL050:
	.long 0
	.long 1067655104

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
	subq	$32, %rsp

	# Arguments: n in %rdi, q in %rsi, flat in %rdx
	movq	%rdi, %r14    # n
	movq	%rsi, %r13    # q
	movq	%rdx, %r12    # flat

	movq	%r14, %rcx   # loop counter i

.Louter:
	testq	%rcx, %rcx
	jle	.Ldone

	movsd	.LLone(%rip), %xmm7  # m = 1.0

	# Inner loop: ii from i-1 to i+1
	movq	%rcx, %r11
	decq	%r11           # ii = i - 1
	movq	%rcx, %r10
	addq	$1, %r10       # end = i + 1

.Linner:
	# Compute base offset for cell ii in q array
	# Q(ii, v) = q[7*(ii+3) + v]
	# So the byte offset for cell ii is 8*(7*(ii+3)) = 56*(ii+3)
	# Let's compute: (ii+3)*56
	movq	%r11, %rbx
	addq	$3, %rbx
	imulq	$56, %rbx    # rbx = 56*(ii+3), base offset for cell ii

	# Q(ii+1, PRES): cell ii+1, index PRES=4
	# offset = rbx + 56 + 32 = rbx + 88
	movsd	88(%r13,%rbx), %xmm8

	# Q(ii-1, PRES): cell ii-1, index PRES=4
	# offset = rbx - 56 + 32 = rbx - 24
	movsd	-24(%r13,%rbx), %xmm9

	# dp = Q(ii+1, PRES) - Q(ii-1, PRES)
	subsd	%xmm9, %xmm8

	# Q(ii+2, PRES): cell ii+2, index PRES=4
	# offset = rbx + 112 + 32 = rbx + 144
	movsd	144(%r13,%rbx), %xmm10

	# Q(ii-2, PRES): cell ii-2, index PRES=4
	# offset = rbx - 112 + 32 = rbx - 80
	movsd	-80(%r13,%rbx), %xmm11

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
.Lad_done:
	movsd	.LLzero(%rip), %xmm13  # ad

	# ad2 = |dp2|
	movsd	%xmm10, %xmm14
	comisd	.LLzero(%rip), %xmm10
	js	.Lneg_ad2
	movsd	%xmm10, %xmm14
	jmp	.Lad2_done
.Lneg_ad2:
	subsd	%xmm10, .LLzero(%rip)
.Lad2_done:
	movsd	.LLzero(%rip), %xmm14  # ad2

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

	# Q(ii, GAMC): cell ii, index GAMC=5
	# offset = rbx + 40
	movsd	40(%r13,%rbx), %xmm0

	# Q(ii, PRES): cell ii, index PRES=4
	# offset = rbx + 32
	movsd	32(%r13,%rbx), %xmm1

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
	# Q(ii+1, VELX): cell ii+1, index VELX=1
	# offset = rbx + 56 + 8 = rbx + 64
	movsd	64(%r13,%rbx), %xmm9

	# Q(ii-1, VELX): cell ii-1, index VELX=1
	# offset = rbx - 56 + 8 = rbx - 48
	movsd	-48(%r13,%rbx), %xmm10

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
	addq	$32, %rsp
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
