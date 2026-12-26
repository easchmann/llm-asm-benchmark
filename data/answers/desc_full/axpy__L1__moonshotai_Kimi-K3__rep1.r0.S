# void axpy(long n, double a, const double *x, double *y)
# System V: n = %rdi, a = %xmm0, x = %rsi, y = %rdx
# Computes: y[i] += a * x[i]  for i in [0, n)

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = {a, a, a, a}

	xor	%eax, %eax			# i = 0
	mov	%rdi, %rcx
	shr	$3, %rcx			# number of full 8-element blocks
	test	%rcx, %rcx
	je	.Lcheck4

	# Main loop: 8 doubles per iteration
	.p2align 4
.Lloop8:
	vmovupd	  (%rsi,%rax,8), %ymm2	# x[i..i+3]
	vmovupd	32(%rsi,%rax,8), %ymm3	# x[i+4..i+7]
	vmovupd	  (%rdx,%rax,8), %ymm4	# y[i..i+3]
	vmovupd	32(%rdx,%rax,8), %ymm5	# y[i+4..i+7]
	vmulpd	%ymm1, %ymm2, %ymm2	# a*x
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm4, %ymm4	# y + a*x
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm4,   (%rdx,%rax,8)
	vmovupd	%ymm5, 32(%rdx,%rax,8)
	add	$8, %rax
	dec	%rcx
	jne	.Lloop8

	# Remainder: up to 7 elements, handled with decreasing widths
.Lcheck4:
	test	$4, %dil
	je	.Lcheck2
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	add	$4, %rax

.Lcheck2:
	test	$2, %dil
	je	.Lcheck1
	vmovupd	(%rsi,%rax,8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2	# low half of ymm1 is {a, a}
	vaddpd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovupd	%xmm2, (%rdx,%rax,8)
	add	$2, %rax

.Lcheck1:
	test	$1, %dil
	je	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
