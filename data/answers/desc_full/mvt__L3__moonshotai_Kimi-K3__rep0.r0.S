	.text
	.globl	mvt
	.type	mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Single pass over A, row by row:
#   x1[i] += dot(A[i,:], y_1)          (vectorized + horizontal reduce)
#   x2[j] += A[i,j] * y_2[i]  for all j (rank-1 update, vectorized)
mvt:
	pushq	%rbx
	movq	%rdi, %rbx
	andq	$-4, %rbx		# rbx = n rounded down to multiple of 4
	xorl	%r10d, %r10d		# r10 = i = 0
	testq	%rdi, %rdi
	jle	.Ldone

.Louter:
	# rax = &A[i*n]  (row pointer)
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%r9,%rax,8), %rax

	vbroadcastsd (%r8,%r10,8), %ymm3	# ymm3 = y_2[i] x4
	vxorpd	%ymm0, %ymm0, %ymm0		# dot-product accumulator
	xorl	%r11d, %r11d			# r11 = j = 0

	# vector loop: 4 columns at a time
.Lvec:
	cmpq	%rbx, %r11
	jge	.Lreduce
	vmovupd	(%rax,%r11,8), %ymm1		# A[i, j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm2		# y_1[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0		# acc += A[i,:] * y_1[:]
	vmovupd	(%rdx,%r11,8), %ymm2		# x2[j..j+3]
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2		# x2[:] += A[i,:] * y_2[i]
	vmovupd	%ymm2, (%rdx,%r11,8)
	addq	$4, %r11
	jmp	.Lvec

	# horizontal sum of ymm0 -> xmm0
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail loop for remaining columns
.Ltail:
	cmpq	%rdi, %r11
	jge	.Lstore
	vmovsd	(%rax,%r11,8), %xmm1		# A[i,j]
	vmovsd	(%rcx,%r11,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0		# dot += A[i,j] * y_1[j]
	vmulsd	(%r8,%r10,8), %xmm1, %xmm2	# A[i,j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r11,8)		# x2[j] += ...
	incq	%r11
	jmp	.Ltail

.Lstore:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	# x1[i] += dot
	vmovsd	%xmm0, (%rsi,%r10,8)
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Louter

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
