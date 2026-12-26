# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64, GNU as, AT&T syntax. SSE2 only (no AVX-512).
#
# Each time step is two sweeps: A->B then B->A.
# Sweep: for interior i,j,k in [1, n-2]:
#   dst = src + 0.125 * ((Di + Dj) + Dk)
#   Dx  = (plus - 2*center) + minus
#
# Register map inside the sweep:
#   r8  = src base        r9  = dst base
#   r10 = row stride  (n*8)            rbp = -row stride
#   r11 = plane stride (n*n*8)         rbx = -plane stride
#   r12 = sweeps remaining (2*tsteps)
#   r13 = n-2 (last interior index)
#   r14 = i   r15 = j   rsi = n
#   rax = src pointer at (i,j,k)   rdx = dst pointer at (i,j,k)
#   rcx = pair counter   rdi = scratch
#   xmm15 = {0.125, 0.125}

	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone

	leaq	(%rdi,%rdi), %r12	# sweeps = 2*tsteps
	movq	%rdx, %r8		# src = A
	movq	%rcx, %r9		# dst = B
	leaq	-2(%rsi), %r13		# n-2
	movq	%rsi, %r10
	shlq	$3, %r10		# row stride in bytes = n*8
	movq	%r10, %r11
	imulq	%rsi, %r11		# plane stride in bytes = n*n*8
	movq	%r10, %rbp
	negq	%rbp			# -row stride
	movq	%r11, %rbx
	negq	%rbx			# -plane stride

	movabsq	$0x3FC0000000000000, %rax	# 0.125
	movq	%rax, %xmm15
	unpcklpd %xmm15, %xmm15

.Lsweep:
	movq	$1, %r14		# i = 1
.Li_loop:
	cmpq	%r13, %r14
	jg	.Li_done
	movq	$1, %r15		# j = 1
.Lj_loop:
	cmpq	%r13, %r15
	jg	.Lj_done

	# offset of element (i, j, 1) in bytes: ((i*n + j)*n + 1)*8
	movq	%r14, %rax
	imulq	%rsi, %rax
	addq	%r15, %rax
	imulq	%rsi, %rax
	incq	%rax
	shlq	$3, %rax
	movq	%rax, %rdi
	leaq	(%r8,%rdi), %rax	# src pointer
	leaq	(%r9,%rdi), %rdx	# dst pointer

	movq	%r13, %rcx
	shrq	$1, %rcx		# number of k-pairs
	testq	%rcx, %rcx
	jz	.Lvec_done

.Lvec_loop:
	movupd	(%rax), %xmm0		# c
	movapd	%xmm0, %xmm1
	addpd	%xmm0, %xmm1		# t = 2c

	movupd	8(%rax), %xmm2		# k+1
	subpd	%xmm1, %xmm2
	movupd	-8(%rax), %xmm5		# k-1
	addpd	%xmm5, %xmm2		# Dk

	movupd	(%rax,%r10), %xmm3	# j+1
	subpd	%xmm1, %xmm3
	movupd	(%rax,%rbp), %xmm5	# j-1
	addpd	%xmm5, %xmm3		# Dj

	movupd	(%rax,%r11), %xmm4	# i+1
	subpd	%xmm1, %xmm4
	movupd	(%rax,%rbx), %xmm5	# i-1
	addpd	%xmm5, %xmm4		# Di

	addpd	%xmm3, %xmm4		# Di + Dj
	addpd	%xmm2, %xmm4		# + Dk
	mulpd	%xmm15, %xmm4		# 0.125 * sum
	addpd	%xmm0, %xmm4		# c + 0.125*sum
	movupd	%xmm4, (%rdx)

	addq	$16, %rax
	addq	$16, %rdx
	decq	%rcx
	jnz	.Lvec_loop

.Lvec_done:
	testq	$1, %r13
	jz	.Lj_next

	# scalar tail: one remaining k
	movsd	(%rax), %xmm0
	movapd	%xmm0, %xmm1
	addsd	%xmm0, %xmm1		# t = 2c

	movsd	8(%rax), %xmm2
	subsd	%xmm1, %xmm2
	addsd	-8(%rax), %xmm2		# Dk

	movsd	(%rax,%r10), %xmm3
	subsd	%xmm1, %xmm3
	addsd	(%rax,%rbp), %xmm3	# Dj

	movsd	(%rax,%r11), %xmm4
	subsd	%xmm1, %xmm4
	addsd	(%rax,%rbx), %xmm4	# Di

	addsd	%xmm3, %xmm4		# Di + Dj
	addsd	%xmm2, %xmm4		# + Dk
	mulsd	%xmm15, %xmm4
	addsd	%xmm0, %xmm4
	movsd	%xmm4, (%rdx)

.Lj_next:
	incq	%r15
	jmp	.Lj_loop

.Lj_done:
	incq	%r14
	jmp	.Li_loop

.Li_done:
	xchgq	%r8, %r9		# swap roles of A and B
	decq	%r12
	jnz	.Lsweep

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
