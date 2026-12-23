# heat3d.S - 3D 7-point heat stencil with double buffering, AVX (no AVX-512).
# void heat3d(long tsteps, long n, double *A, double *B)
#   A and B are n x n x n, index (i,j,k) at (i*n + j)*n + k.
#   Interior 1 <= i,j,k <= n-2 only; boundaries of both arrays fixed.

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(%rdi,%rdi), %rbx	# rbx = 2*tsteps half-steps (A->B, then B->A, ...)
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r10		# r10 = src = A
	movq	%rcx, %r11		# r11 = dst = B

.Lhalf:
	movq	%r12, %r13
	shlq	$3, %r13		# r13 = 8*n   (row stride in j direction)
	movq	%r12, %rax
	imulq	%r13, %rax		# rax = 8*n*n (row stride in i direction)

	# Initialise row pointers for (i=1, j=1), k offset 1 (first interior k)
	leaq	8(%r10,%r13), %rbp	# rbp = center row, i-1
	leaq	(%rbp,%rax), %r8	# r8  = center row
	leaq	(%r8,%rax), %r9		# r9  = center row, i+1
	leaq	8(%r11,%rax), %rdi
	addq	%r13, %rdi		# rdi = dst row
	movq	%r8, %r14
	subq	%r13, %r14		# r14 = center row, j-1
	leaq	(%r8,%r13), %r15	# r15 = center row, j+1

	movq	%r12, %rsi
	subq	$2, %rsi		# rsi = n-2 outer (i) iterations

.Li_loop:
	movq	%rsi, %rcx		# rcx = n-2 inner (j) iterations
.Lj_loop:
	# count = n-2 interior elements in k; full 4-lane chunks + remainder
	movq	%r12, %rdx
	subq	$2, %rdx		# count = n-2
	movq	%rdx, %rax
	shrq	$2, %rax		# full chunks
	andq	$3, %rdx		# remainder elements (0..3)

	testq	%rax, %rax
	je	.Lk_rem
.Lk_full:
	vmovupd	(%r8), %ymm0		# center
	vmovupd	-8(%r8), %ymm1		# k-1
	vaddpd	8(%r8), %ymm1, %ymm1	# + k+1
	vmovupd	(%r14), %ymm2		# j-1
	vaddpd	(%r15), %ymm2, %ymm2	# + j+1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rbp), %ymm2		# i-1
	vaddpd	(%r9), %ymm2, %ymm2	# + i+1
	vaddpd	%ymm2, %ymm1, %ymm1	# sum of six neighbours
	vmulpd	.Lc6(%rip), %ymm0, %ymm3
	vsubpd	%ymm3, %ymm1, %ymm1	# sum - 6*center
	vmulpd	.Lc125(%rip), %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1	# center + 0.125*(...)
	vmovupd	%ymm1, (%rdi)

	addq	$32, %rbp
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %rdi
	addq	$32, %r14
	addq	$32, %r15
	decq	%rax
	jne	.Lk_full

.Lk_rem:
	testq	%rdx, %rdx
	je	.Lrow_done
	# build mask with lowest rdx sign bits set
	leaq	.Lmasks(%rip), %rax
	decq	%rdx
	shlq	$5, %rdx
	vmovdqu	(%rax,%rdx), %ymm4

	vmaskmovpd	(%r8), %ymm4, %ymm0		# center
	vmaskmovpd	-8(%r8), %ymm4, %ymm1		# k-1
	vmaskmovpd	8(%r8), %ymm4, %ymm2		# k+1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmaskmovpd	(%r14), %ymm4, %ymm2		# j-1
	vmaskmovpd	(%r15), %ymm4, %ymm3		# j+1
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmaskmovpd	(%rbp), %ymm4, %ymm2		# i-1
	vmaskmovpd	(%r9), %ymm4, %ymm3		# i+1
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	.Lc6(%rip), %ymm0, %ymm3
	vsubpd	%ymm3, %ymm1, %ymm1
	vmulpd	.Lc125(%rip), %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmaskmovpd	%ymm1, %ymm4, (%rdi)		# masked store: no boundary writes

.Lrow_done:
	# next j row
	addq	%r13, %rbp
	addq	%r13, %r8
	addq	%r13, %r9
	addq	%r13, %rdi
	addq	%r13, %r14
	addq	%r13, %r15
	decq	%rcx
	jne	.Lj_loop

	# skip boundary rows to reach (i+1, j=1) from (i, j=n-1)
	leaq	(%r13,%r13), %rax
	addq	%rax, %rbp
	addq	%rax, %r8
	addq	%rax, %r9
	addq	%rax, %rdi
	addq	%rax, %r14
	addq	%rax, %r15
	decq	%rsi
	jne	.Li_loop

	# swap source and destination for the next half step
	movq	%r10, %rax
	movq	%r11, %r10
	movq	%rax, %r11
	decq	%rbx
	jne	.Lhalf

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
.Lmasks:				# vmaskmovpd masks for tail of 1, 2, 3 elements
	.quad	-1, 0, 0, 0
	.quad	-1, -1, 0, 0
	.quad	-1, -1, -1, 0
.Lc125:
	.double	0.125, 0.125, 0.125, 0.125
.Lc6:
	.double	6.0, 6.0, 6.0, 6.0

	.section .note.GNU-stack,"",@progbits
