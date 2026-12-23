# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
#                 tmp=rcx, x=r8, y=r9
#
# Per row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
#
# 256-bit AVX kernel (4 doubles per iteration) over the row, scalar
# tail for n & 3 elements.  Important: A and B are row streams
# (base + 8*i*n), while x is a plain vector re-read from its base for
# every row -- x is NOT advanced across rows.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save the array base pointers / running output pointers.
	movq	%rsi, %rbx		# rbx = A base
	movq	%rdx, %rbp		# rbp = B base
	movq	%r8,  %r14		# r14 = x base  (reused every row)
	movq	%rcx, %r12		# r12 = running tmp pointer
	movq	%r9,  %r13		# r13 = running y pointer

	# rcx = vectorized length in bytes = (n & ~3) * 8
	movq	%rdi, %rcx
	andq	$-4, %rcx
	shlq	$3, %rcx
	# r15 = scalar tail count = n & 3
	movq	%rdi, %r15
	andq	$3, %r15
	# kept: rdi = n, xmm0 = alpha, xmm1 = beta
	xorl	%r11d, %r11d		# r11 = row index i = 0

.Lrow_loop:
	# Row pointers: A/B rows at base + 8*i*n ; x always starts at its base.
	movq	%r11, %rax
	imulq	%rdi, %rax		# rax = i * n
	shlq	$3, %rax		# rax = 8 * i * n (byte offset)
	leaq	(%rbx,%rax,1), %r8	# r8 = &A[i*n]
	leaq	(%rbp,%rax,1), %r9	# r9 = &B[i*n]
	movq	%r14, %r10		# r10 = x base (row i re-reads x[0..n-1])

	vxorps	%ymm2, %ymm2, %ymm2	# accA: 4 lane partial sums (A row)
	vxorps	%ymm3, %ymm3, %ymm3	# accB: 4 lane partial sums (B row)
	xorl	%esi, %esi		# rsi = byte offset within the row

	testq	%rcx, %rcx
	je	.Ltail_init		# n < 4: no vector part
.Lvec_loop:
	vmovupd	(%r10,%rsi,1), %ymm4	# x[j..j+3]
	vmovupd	(%r8,%rsi,1), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5	# A chunk * x chunk
	vaddpd	%ymm5, %ymm2, %ymm2	# accA +=
	vmovupd	(%r9,%rsi,1), %ymm6	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6	# B chunk * x chunk
	vaddpd	%ymm6, %ymm3, %ymm3	# accB +=
	addq	$32, %rsi
	cmpq	%rcx, %rsi		# offset < vecLimit bytes?
	jb	.Lvec_loop

.Ltail_init:
	# Zero the scalar tail accumulators (needed even with no tail,
	# since the reduction below adds them unconditionally).
	vxorps	%xmm7, %xmm7, %xmm7	# tail accA
	vxorps	%xmm6, %xmm6, %xmm6	# tail accB
	testq	%r15, %r15
	je	.Lreduce
	movq	%r15, %rax		# tail iteration counter
.Ltail_loop:
	vmovsd	(%r8,%rsi,1), %xmm5	# A element
	vmulsd	(%r10,%rsi,1), %xmm5, %xmm5	# * x[k]
	vaddsd	%xmm5, %xmm7, %xmm7
	vmovsd	(%r9,%rsi,1), %xmm5	# B element
	vmulsd	(%r10,%rsi,1), %xmm5, %xmm5	# * x[k]
	vaddsd	%xmm5, %xmm6, %xmm6
	addq	$8, %rsi
	decq	%rax
	jne	.Ltail_loop

.Lreduce:
	# Horizontal sum of the 4 lane partials: first add the two halves,
	# then add low+high with a shuffle, then fold in the scalar tail.
	vextractf128	$1, %ymm2, %xmm5	# lanes d2, d3
	vaddpd	%xmm5, %xmm2, %xmm2		# (d0+d2, d1+d3)
	vshufpd	$1, %xmm2, %xmm2, %xmm5		# copy high lane (d1+d3) to low
	vaddsd	%xmm5, %xmm2, %xmm2		# full vector sum
	vaddsd	%xmm7, %xmm2, %xmm2		# + tail -> dotA

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vshufpd	$1, %xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm6, %xmm3, %xmm3		# -> dotB

	vmovsd	%xmm2, (%r12)			# tmp[i] = dotA (unscaled)
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * dotA
	vmulsd	%xmm1, %xmm3, %xmm3		# beta * dotB
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13)			# y[i]

	addq	$8, %r12
	addq	$8, %r13
	incq	%r11
	cmpq	%rdi, %r11		# i < n?
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gesummv, .-gesummv
