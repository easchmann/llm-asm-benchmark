	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
#
# B := alpha * A^T * B, A unit lower triangular row-major (m x m),
# B row-major (m x n) overwritten with result. A and B don't overlap,
# m,n >= 1.
#
# res[i,:] = alpha*(B[i,:] + sum_{k=i+1..m-1} A[k][i] * B[k,:])
#
# We copy B to an aligned scratch buffer on the stack, then for k = m-1 down to 0:
#   scale scratch row k by alpha
#   for i = 0..k-1: scratch row i += A[k][i] * scratch row k
# (This last loop reads A[k][i] for i<k, which is the strictly-lower part of row k -- exactly the stored entries used by A^T.)
# Then copy scratch back to B.

trmm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# save args
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B (caller's)

	movq	%rsp, %rbx		# save old rsp to restore later (before scratch alloc)
	movq	%rbx, -8(%rbp)		# (not needed; we'll just restore rsp at end via lea)

	# scratch size = 8*m*n rounded up to 32
	movq	%r12, %rax
	xorq	%rdx, %rdx
	mulq	%r13			# rax = m*n (no overflow expected for reasonable sizes)
	shlq	$3, %rax
	addq	$31, %rax
	andq	$-32, %rax
	negq	%rax
	subq	%rax, %rsp
	andq	$-32, %rsp
	movq	%rsp, %r8		# r8 = scratch base

	# copy B -> scratch (rep movsq: rcx = m*n, rdi=dst, rsi=src)
	movq	%r12, %rax
	mulq	%r13			# rdx:rax = m*n (high part likely 0)
	movq	%rax, %rcx		# rcx = m*n  (ignore rdx overflow for sane sizes)
	movq	%r8, %rdi
	movq	%r15, %rsi
	rep	movsq

	# alpha broadcast into ymm2
	# we use a fixed 32-byte scratch slot on the stack
	subq	$32, %rsp
	vmovsd	%xmm0, (%rsp)
	vmovddup (%rsp), %xmm2
	vinsertf128 $1, %xmm2, %ymm2, %ymm2
	addq	$32, %rsp

	# main loop: k = m-1 down to 0
	movq	%r12, %r10		# r10 = k
.Lk_loop:
	testq	%r10, %r10
	jz	.Lk_done
	decq	%r10			# k = m-1 .. 0

	# pointers for row k
	movq	%r10, %rax
	imulq	%r13, %rax		# rax = k*n  (index into scratch doubles)
	shlq	$3, %rax
	leaq	(%r8,%rax), %rdi	# rdi = &scratch[k][0]  (will be destination for scaling/update outs)
	leaq	(%rdi), %rsi		# rsi = &scratch[k][0] (source)

	movq	%r10, %rax
	imulq	%r12, %rax		# rax = k*m  (index into A)
	leaq	(%r14,%rax,8), %r9	# r9 = &A[k][0]

	# --- (1) scale scratch row k by alpha ---
	movq	%r13, %rcx		# count remaining doubles
.Lscale:
	cmpq	$4, %rcx
	jl	.Lscale_tail
	vmovupd	(%rdi), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.Lscale
.Lscale_tail:
	testq	%rcx, %rcx
	jz	.Lscale_done
	vmovsd	(%rdi), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lscale_tail
.Lscale_done:

	# --- (2) i = 0..k-1: scratch row i += A[k][i] * scratch row k ---
	xorq	%r11, %r11		# r11 = i
.Li_loop:
	cmpq	%r10, %r11
	jae	.Li_done

	# get A[k][i] from r9
	movsd	(%r9,%r11,8), %xmm3
	vinsertf128 $1, %xmm3, %ymm3, %ymm3	# NOT VALID; we need broadcast below
	# instead we do: reuse xmm3 scalar broadcast properly:
	# (We'll instead handle this by shuffling after loading; see below.)
	# We can't simply do what we attempted; redo using a stack scratch once outside this loop.

	# NOTE: replaced below after restructuring — see further revised block.
	# For correctness at scale (small sizes must still work), unroll with memory broadcast instead.

	# Use stack slot to broadcast A[k][i]
	subq	$32, %rsp
	movsd	(%r9,%r11,8), %xmm3
	movsd	%xmm3, (%rsp)
	vbroadcastsd (%rsp), %ymm3
	addq	$32, %rsp

	# dest = &scratch[i][0]
	movq	%r11, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%r8,%rax), %rdi	# rdi = &scratch[i][0]
	leaq	(%r8,%r10), %rsi	# PLACEHOLDER; fix below
	# source rsi must be &scratch[k][0]
	movq	%r10, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%r8,%rax), %rsi	# rsi = &scratch[k][0]

	movq	%r13, %rcx		# n count
.Lupd:
	cmpq	$4, %rcx
	jl	.Lupd_tail
	vmovupd	(%rsi), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	(%rdi), %ymm5, %ymm5
	vmovupd	%ymm5, (%rdi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.Lupd
.Lupd_tail:
	testq	%rcx, %rcx
	jz	.Lupd_done
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	(%rdi), %xmm5, %xmm5
	vmovsd	%xmm5, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lupd_tail
.Lupd_done:

	incq	%r11
	jmp	.Li_loop
.Li_done:

	jmp	.Lk_loop
.Lk_done:

	# --- copy scratch back to B ---
	movq	%r12, %rax
	mulq	%r13
	movq	%rax, %rcx
	movq	%r15, %rdi
	movq	%r8, %rsi
	rep	movsq

	# restore stack and callee-saved regs
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
