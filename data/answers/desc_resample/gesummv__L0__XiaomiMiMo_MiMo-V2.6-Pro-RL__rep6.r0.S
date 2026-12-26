	.file	"gesummv.S"
	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V AMD64 ABI arguments:
	#   rdi = n, xmm0 = alpha, xmm1 = beta
	#   rsi = A (row-major n x n), rdx = B (row-major n x n)
	#   rcx = tmp (n), r8 = x (n), r9 = y (n)
	pushq	%rbx

	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r11
	shlq	$3, %r11		# r11 = 8*n = row stride in bytes
	movq	%rdi, %rbx		# rbx = number of rows left
	.p2align 4
.Louter:
	xorl	%eax, %eax		# j = 0

	# ---- vector body: 8 columns per iteration (two ymm chunks) ----
	movq	%rdi, %r10
	andq	$-8, %r10		# r10 = 8*floor(n/8)
	vpxor	%ymm2, %ymm2, %ymm2	# accumulator A, chunk 1
	vpxor	%ymm3, %ymm3, %ymm3	# accumulator B, chunk 1
	vpxor	%ymm4, %ymm4, %ymm4	# accumulator A, chunk 2
	vpxor	%ymm5, %ymm5, %ymm5	# accumulator B, chunk 2
	testq	%r10, %r10
	je	.Lvec4

	.p2align 4
.Lvec8:
	vmovups	(%r8,%rax,8),   %ymm6	# x[j..j+3]
	vmovups	(%rsi,%rax,8),  %ymm7	# A[i][j..j+3]
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm2
	vmovups	(%rdx,%rax,8),  %ymm8	# B[i][j..j+3]
	vmulpd	%ymm6, %ymm8, %ymm8
	vaddpd	%ymm3, %ymm8, %ymm3

	vmovups	32(%r8,%rax,8),  %ymm6	# x[j+4..j+7]
	vmovups	32(%rsi,%rax,8), %ymm7	# A[i][j+4..j+7]
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm4
	vmovups	32(%rdx,%rax,8), %ymm8	# B[i][j+4..j+7]
	vmulpd	%ymm6, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm8, %ymm5

	addq	$8, %rax
	cmpq	%r10, %rax
	jb	.Lvec8

	# ---- one more ymm chunk if 4..7 columns remain ----
.Lvec4:
	movq	%rdi, %r10
	subq	%rax, %r10		# r10 = n - j
	cmpq	$4, %r10
	jl	.Ltail

	vmovups	(%r8,%rax,8),  %ymm6	# x[j..j+3]
	vmovups	(%rsi,%rax,8), %ymm7	# A[i][j..j+3]
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm2
	vmovups	(%rdx,%rax,8), %ymm8	# B[i][j..j+3]
	vmulpd	%ymm6, %ymm8, %ymm8
	vaddpd	%ymm3, %ymm8, %ymm3
	addq	$4, %rax

	# ---- scalar tail: 0..3 remaining columns ----
.Ltail:
	vpxor	%xmm10, %xmm10, %xmm10	# tail accumulator for tmp[i]
	vpxor	%xmm11, %xmm11, %xmm11	# tail accumulator for y[i]
	cmpq	%rdi, %rax
	jge	.Lreduce

	.p2align 4
.Ltail_loop:
	vmovsd	(%r8,%rax,8),  %xmm7	# x[j]
	vmovsd	(%rsi,%rax,8), %xmm6	# A[i][j]
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm10, %xmm6, %xmm10
	vmovsd	(%rdx,%rax,8), %xmm6	# B[i][j]
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm11, %xmm6, %xmm11
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ltail_loop

	# ---- horizontal reduction and final combination ----
.Lreduce:
	vaddpd	%ymm4, %ymm2, %ymm2	# combine the two A chunks
	vaddpd	%ymm5, %ymm3, %ymm3	# combine the two B chunks

	vextractf128 $1, %ymm2, %xmm6
	vaddpd	%xmm2, %xmm6, %xmm6	# [a0+a2, a1+a3]
	vshufpd	$1, %xmm6, %xmm6, %xmm7
	vaddsd	%xmm6, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm7, %xmm2	# xmm2 = tmp[i]

	vextractf128 $1, %ymm3, %xmm6
	vaddpd	%xmm3, %xmm6, %xmm6
	vshufpd	$1, %xmm6, %xmm6, %xmm7
	vaddsd	%xmm6, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm7, %xmm3	# xmm3 = sum_j B[i][j]*x[j]

	vmovsd	%xmm2, (%rcx)		# tmp[i] = dot(A row, x)
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * sum_j B[i][j]*x[j]
	vaddsd	%xmm3, %xmm2, %xmm2	# alpha*tmp[i] + beta*y[i]
	vmovsd	%xmm2, (%r9)		# y[i] = ...

	# ---- next row ----
	addq	$8, %rcx		# &tmp[i+1]
	addq	$8, %r9			# &y[i+1]
	addq	%r11, %rsi		# next row of A
	addq	%r11, %rdx		# next row of B
	decq	%rbx
	jnz	.Louter

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
