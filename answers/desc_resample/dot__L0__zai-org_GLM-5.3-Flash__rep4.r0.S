# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 System V, Linux
# Uses AVX (256-bit) for the main loop, scalar remainder loop.
# Result is returned in xmm0.

	.text
	.globl	dot
	.type	dot, @function
dot:
	# %rdi = n, %rsi = x, %rdx = y
	# %rax = remaining count
	# %ymm0 = accumulator, %ymm1/%ymm2 = temporaries

	movq	%rdi, %rax			# remaining = n
	vxorpd	%ymm0, %ymm0, %ymm0		# acc = 0.0

	# ---- main 4-wide vector loop ----
.Lvec_loop:
	cmpq	$4, %rax
	jl	.Ltail				# while (remaining >= 4)

	vmovupd	(%rsi), %ymm1			# load 4 doubles from x
	vmovupd	(%rdx), %ymm2			# load 4 doubles from y
	vmulpd	%ymm1, %ymm2, %ymm1		# x[i..i+3] * y[i..i+3]
	vaddpd	%ymm0, %ymm1, %ymm1		# acc += products
	vmovapd	%ymm1, %ymm0

	addq	$32, %rsi			# x += 4
	addq	$32, %rdx			# y += 4
	subq	$4, %rax			# remaining -= 4
	jmp	.Lvec_loop

	# ---- scalar remainder loop ----
.Ltail:
	testq	%rax, %rax
	jle	.Ldone
.Lscalar_loop:
	vmovsd	(%rsi), %xmm1			# x[i]
	vmulsd	(%rdx), %xmm1, %xmm1		# x[i] * y[i]
	vaddsd	%xmm0, %xmm1, %xmm1		# acc += product
	vmovapd	%xmm1, %xmm0

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jne	.Lscalar_loop

.Ldone:
	# horizontal sum of the 4 accumulator lanes
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper 2 lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	vhaddpd	%xmm0, %xmm0, %xmm0		# xmm0[0] = full sum

	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
