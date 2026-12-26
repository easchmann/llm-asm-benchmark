	.text
	.globl spark_cfldt
	.type spark_cfldt, @function

spark_cfldt:
	# rdi = n
	# rsi = q
	# xmm0 = dx
	# xmm1 = cfl

	# If n == 0, return DBL_MAX
	testq	%rdi, %rdi
	je	.Ln_zero

	# inv_dx = 1.0 / dx
	movsd	%xmm0, %xmm2
	movsd	.Lone, %xmm0
	divsd	%xmm2, %xmm0
	movsd	%xmm0, %xmm5

	# maxrate = 0.0
	movsd	.Lzero, %xmm7

	movq	$0, %rcx
	movq	%rdi, %r9
	jmp	.Lloop_test

.Lloop_body:
	movq	%rcx, %rax
	leaq	(, %rax, 7), %rax
	shlq	$3, %rax

	movsd	(%rsi,%rax), %xmm0
	movsd	8(%rsi,%rax), %xmm1
	movsd	32(%rsi,%rax), %xmm2
	movsd	40(%rsi,%rax), %xmm3

	movsd	%xmm1, %xmm4
	andpd	.Lmask, %xmm4

	mulsd	%xmm2, %xmm3
	divsd	%xmm0, %xmm3
	sqrtsd	%xmm3, %xmm3

	addsd	%xmm3, %xmm4

	mulsd	%xmm5, %xmm4

	comisd	%xmm7, %xmm4
	jbe	.Lskip
	movsd	%xmm4, %xmm7

.Lskip:
	incq	%rcx

.Lloop_test:
	cmpq	%rcx, %r9
	jl	.Lloop_body

	ucomisd	.Lzero, %xmm7
	jbe	.Lret_max
	movsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	ret

.Lret_max:
	movsd	.Ldmax, %xmm0
	ret

.Ln_zero:
	movsd	.Ldmax, %xmm0
	ret

	.section .rodata
	.align 8
.Lone:
	.quad	0x3FF0000000000000
.Lzero:
	.quad	0x0000000000000000
.Lmask:
	.quad	0x7FFFFFFFFFFFFFFF
.Ldmax:
	.quad	0x7FEFFFFFFFFFFFFF
	.text

	.size spark_cfldt, .-spark_cfldt
