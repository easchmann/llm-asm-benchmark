#include-free GNU as (AT&T syntax) file

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# One 5-point sweep: reads from \src, writes interior of \dst.
#   rbx = row i, rsi = column j
#   rbp = src row i, r12 = src row i+1, r13 = src row i-1, r14 = dst row i
#   r11 = n-1 (loop bound), r15 = row stride in bytes, xmm15 = 0.2
.macro sweep src, dst
	movq	$1, %rbx
.Lrow\@:
	cmpq	%r11, %rbx
	jge	.Lrowend\@
	movq	%rbx, %rax
	imulq	%r15, %rax
	leaq	(\src,%rax), %rbp
	leaq	(%rbp,%r15), %r12
	movq	%rbp, %r13
	subq	%r15, %r13
	leaq	(\dst,%rax), %r14
	movq	$1, %rsi
.Lcol\@:
	cmpq	%r11, %rsi
	jge	.Lcolend\@
	movsd	(%rbp,%rsi,8), %xmm0
	addsd	-8(%rbp,%rsi,8), %xmm0
	addsd	8(%rbp,%rsi,8), %xmm0
	addsd	(%r12,%rsi,8), %xmm0
	addsd	(%r13,%rsi,8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r14,%rsi,8)
	incq	%rsi
	jmp	.Lcol\@
.Lcolend\@:
	incq	%rbx
	jmp	.Lrow\@
.Lrowend\@:
.endm

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lret

	movabsq	$0x3FC999999999999A, %rax	# 0.2
	movq	%rax, %xmm15

	movq	%rsi, %r15
	shlq	$3, %r15			# stride = n*8 bytes
	leaq	-1(%rsi), %r11			# n-1

	movq	%rdi, %r8			# time counter

.Ltime:
	sweep	%rdx, %rcx			# B = stencil(A)
	sweep	%rcx, %rdx			# A = stencil(B)
	decq	%r8
	jnz	.Ltime

.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
