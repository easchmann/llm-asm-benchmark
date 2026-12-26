	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	# System V: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = alpha in all 4 lanes

	movq	%rsi, %r12
	andq	$-4, %r12			# r12 = n & ~3 (vector limit)

	xorq	%r9, %r9			# r9  = i = 0
	movq	%rcx, %r8			# r8  = &B[i][0]
	movq	%rdx, %r13			# r13 = &A[i][i]

.Lrow:
	leaq	1(%r9), %r11			# r11 = k = i+1
	leaq	(%r13,%rdi,8), %rax		# rax = &A[k][i] = &A[i+1][i]
	leaq	(%r8,%rsi,8), %r10		# r10 = &B[k][0] = &B[i+1][0]

.Lkloop:
	cmpq	%rdi, %r11
	jge	.Lscale				# no k > i  ->  only scale the row

	vbroadcastsd	(%rax), %ymm2		# ymm2 = A[k][i] (strictly lower part)

	xorq	%rbx, %rbx			# j = 0
	cmpq	%r12, %rbx
	jge	.Lkscalar

.Lkvec:
	vmovupd	(%r8,%rbx,8), %ymm3		# B[i][j..j+3]
	vmovupd	(%r10,%rbx,8), %ymm4		# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4		# A[k][i] * B[k][j..]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	cmpq	%r12, %rbx
	jl	.Lkvec

.Lkscalar:
	movq	%r12, %rbx
.Lkscal:
	cmpq	%rsi, %rbx
	jge	.Lknext
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	(%rax), %xmm4, %xmm4		# A[k][i] * B[k][j]
	vaddsd	(%r8,%rbx,8), %xmm4, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	addq	$1, %rbx
	jmp	.Lkscal

.Lknext:
	leaq	(%rax,%rdi,8), %rax		# next row of A  (+= 8*m)
	leaq	(%r10,%rsi,8), %r10		# next row of B  (+= 8*n)
	addq	$1, %r11
	jmp	.Lkloop

.Lscale:
	xorq	%rbx, %rbx
	cmpq	%r12, %rbx
	jge	.LsScalar

.LsVec:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3		# alpha * B[i][j..]
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	cmpq	%r12, %rbx
	jl	.LsVec

.LsScalar:
	movq	%r12, %rbx
.LsScal:
	cmpq	%rsi, %rbx
	jge	.Lrowend
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	addq	$1, %rbx
	jmp	.LsScal

.Lrowend:
	addq	$1, %r9				# i++
	leaq	(%r8,%rsi,8), %r8		# &B[i][0]  (+= 8*n)
	leaq	(%r13,%rdi,8), %r13
	addq	$8, %r13			# &A[i][i]  (+= 8*(m+1))
	cmpq	%rdi, %r9
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
