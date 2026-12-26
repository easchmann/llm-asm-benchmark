	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# arguments:
	#   rdi = n, xmm0 = alpha, xmm1 = beta
	#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	#   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
	vbroadcastsd	%xmm0, %ymm8		# alpha in every lane (saved; xmm0 may be clobbered)
	vbroadcastsd	%xmm1, %ymm9		# beta  in every lane

	# scratch buffer T of n doubles, padded to a multiple of 4, 32-byte aligned
	leaq	31(,%rdi,8), %rax
	andq	$-32, %rax
	andq	$-32, %rsp
	subq	%rax, %rsp
	movq	%rsp, %rbx			# T

	# ---------------- phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	%rdi, %r10
	shlq	$3, %r10			# row stride in bytes
	movq	%rdi, %r11
	andq	$-4, %r11			# n rounded down to a multiple of 4
	xorl	%eax, %eax			# i
	movq	%rsi, %r14			# &A[i][0]
1:	cmpq	%rdi, %rax
	jge	5f
	vbroadcastsd	(%rdx,%rax,8), %ymm4	# u1[i]
	vbroadcastsd	(%r8,%rax,8), %ymm5	# u2[i]
	xorl	%r15d, %r15d			# j
2:	cmpq	%r11, %r15
	jge	3f
	vmovupd	(%r14,%r15,8), %ymm0		# A[i][j..j+3]
	vmovupd	(%rcx,%r15,8), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1		# u1[i] * v1[j]
	vmovupd	(%r9,%r15,8), %ymm2
	vmulpd	%ymm5, %ymm2, %ymm2		# u2[i] * v2[j]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r15,8)
	addq	$4, %r15
	jmp	2b
3:	cmpq	%rdi, %r15
	jge	4f
	vmulsd	(%rcx,%r15,8), %xmm4, %xmm0	# scalar tail
	vmulsd	(%r9,%r15,8), %xmm5, %xmm1
	vaddsd	(%r14,%r15,8), %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r15,8)
	incq	%r15
	jmp	3b
4:	addq	%r10, %r14
	incq	%rax
	jmp	1b
5:
	# ---------------- phase 2: T[i] = sum_j A[j][i]*y[j]; x[i] += beta*T[i]
	# zero T (buffer size is a whole number of 4-double blocks)
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	3(%rdi), %rax
	shrq	$2, %rax
	movq	%rbx, %r15
6:	vmovapd	%ymm0, (%r15)
	addq	$32, %r15
	subq	$1, %rax
	jne	6b

	movq	32(%rbp), %r10			# y
	movq	%rdi, %r15
	shlq	$3, %r15			# row stride in bytes
	movq	%rdi, %r14
	andq	$-4, %r14			# vector bound
	xorl	%r12d, %r12d			# j
	movq	%rsi, %r13			# &A[j][0]
7:	cmpq	%rdi, %r12
	jge	11f
	vbroadcastsd	(%r10,%r12,8), %ymm7	# y[j]
	xorl	%eax, %eax			# i
8:	cmpq	%r14, %rax
	jge	9f
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	%ymm7, %ymm1, %ymm1
	vaddpd	(%rbx,%rax,8), %ymm1, %ymm1	# T[i] += A[j][i]*y[j], j ascending per i
	vmovupd	%ymm1, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	8b
9:	cmpq	%rdi, %rax
	jge	10f
	vmulsd	(%r13,%rax,8), %xmm7, %xmm1
	vaddsd	(%rbx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	incq	%rax
	jmp	9b
10:	addq	%r15, %r13
	incq	%r12
	jmp	7b
11:
	movq	24(%rbp), %r11			# x
	xorl	%eax, %eax
12:	cmpq	%r14, %rax
	jge	13f
	vmulpd	(%rbx,%rax,8), %ymm9, %ymm0	# beta * T[i]
	vaddpd	(%r11,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	jmp	12b
13:	cmpq	%rdi, %rax
	jge	14f
	vmulsd	(%rbx,%rax,8), %xmm9, %xmm0
	vaddsd	(%r11,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	jmp	13b
14:
	# ---------------- phase 3: x[i] += z[i]
	movq	40(%rbp), %r10			# z
	xorl	%eax, %eax
15:	cmpq	%r14, %rax
	jge	16f
	vmovupd	(%r11,%rax,8), %ymm0
	vaddpd	(%r10,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	jmp	15b
16:	cmpq	%rdi, %rax
	jge	17f
	vmovsd	(%r11,%rax,8), %xmm0
	vaddsd	(%r10,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	jmp	16b
17:
	# ---------------- phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
	# 8 rows at a time: 8 independent scalar chains, each summing j in
	# ascending order (same arithmetic order as the reference loop)
	movq	16(%rbp), %r10			# w
	movq	%rsi, %r13			# &A[i][0]
	xorl	%eax, %eax			# i
18:	leaq	8(%rax), %rcx
	cmpq	%rdi, %rcx
	jg	21f				# fewer than 8 rows left
	leaq	(%r13,%r15), %rdx		# row pointers for rows i..i+7
	leaq	(%rdx,%r15), %r8
	leaq	(%r8,%r15), %r9
	leaq	(%r9,%r15), %rbx
	leaq	(%rbx,%r15), %rsi
	leaq	(%rsi,%r15), %r12
	leaq	(%r12,%r15), %r14
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	xorl	%ecx, %ecx			# j
19:	vmovsd	(%r11,%rcx,8), %xmm9		# x[j]
	vmulsd	(%r13,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	vmulsd	(%rdx,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm1, %xmm1
	vmulsd	(%r8,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2
	vmulsd	(%r9,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm3, %xmm3
	vmulsd	(%rbx,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm4, %xmm4
	vmulsd	(%rsi,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm5, %xmm5
	vmulsd	(%r12,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm6, %xmm6
	vmulsd	(%r14,%rcx,8), %xmm9, %xmm10
	vaddsd	%xmm10, %xmm7, %xmm7
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	19b

	vmulsd	%xmm8, %xmm0, %xmm0		# alpha * s
	vaddsd	(%r10,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rax,8)
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	8(%r10,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, 8(%r10,%rax,8)
	vmulsd	%xmm8, %xmm2, %xmm2
	vaddsd	16(%r10,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, 16(%r10,%rax,8)
	vmulsd	%xmm8, %xmm3, %xmm3
	vaddsd	24(%r10,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, 24(%r10,%rax,8)
	vmulsd	%xmm8, %xmm4, %xmm4
	vaddsd	32(%r10,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, 32(%r10,%rax,8)
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	40(%r10,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, 40(%r10,%rax,8)
	vmulsd	%xmm8, %xmm6, %xmm6
	vaddsd	48(%r10,%rax,8), %xmm6, %xmm6
	vmovsd	%xmm6, 48(%r10,%rax,8)
	vmulsd	%xmm8, %xmm7, %xmm7
	vaddsd	56(%r10,%rax,8), %xmm7, %xmm7
	vmovsd	%xmm7, 56(%r10,%rax,8)

	leaq	(%r13,%r15,8), %r13		# advance 8 rows
	addq	$8, %rax
	jmp	18b
21:	cmpq	%rdi, %rax			# leftover rows, one at a time
	jge	24f
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%ecx, %ecx
22:	vmovsd	(%r13,%rcx,8), %xmm1
	vmulsd	(%r11,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	22b
	vmulsd	%xmm8, %xmm0, %xmm0
	vaddsd	(%r10,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rax,8)
	addq	%r15, %r13
	incq	%rax
	jmp	21b
24:
	vzeroupper
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
