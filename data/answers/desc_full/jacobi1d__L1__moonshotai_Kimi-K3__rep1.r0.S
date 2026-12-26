/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * repeat tsteps times:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 *
 * Boundaries (index 0 and n-1) of A and B are never written.
 * Uses AVX (256-bit, 4 doubles/vector); no AVX-512; no external calls.
 */

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata.cst8,"aM",@progbits,8
	.p2align	3
.LCthree:
	.double	3.0

	.text
	.p2align	4
jacobi1d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %rbx		# rbx = remaining timesteps
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r13		# r13 = A
	movq	%rcx, %r14		# r14 = B

	vbroadcastsd	.LCthree(%rip), %ymm3	# ymm3 = {3.0, 3.0, 3.0, 3.0}

	leaq	-5(%r12), %r8		# r8 = n-5: max start index for a 4-wide vector
	leaq	-1(%r12), %r9		# r9 = n-1: scalar loop bound (i <= n-2)

	testq	%rbx, %rbx		# guard against tsteps == 0
	je	.Lret

	.p2align	4
.Ltstep:
	# ------------------------------------------------------------
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1 .. n-2
	# ------------------------------------------------------------
	movl	$1, %eax		# i = 1
	cmpq	%r8, %rax
	jg	.Lb_tail

	.p2align	4
.Lb_vec:
	vmovupd	-8(%r13,%rax,8), %ymm0	# A[i-1 .. i+2]
	vaddpd	(%r13,%rax,8), %ymm0, %ymm0	# + A[i .. i+3]
	vaddpd	8(%r13,%rax,8), %ymm0, %ymm0	# + A[i+1 .. i+4]
	vdivpd	%ymm3, %ymm0, %ymm0	# / 3
	vmovupd	%ymm0, (%r14,%rax,8)	# B[i .. i+3]
	addq	$4, %rax
	cmpq	%r8, %rax
	jle	.Lb_vec

.Lb_tail:
	cmpq	%r9, %rax
	jge	.Lb_done

	.p2align	4
.Lb_scalar:
	vmovsd	-8(%r13,%rax,8), %xmm0
	vaddsd	(%r13,%rax,8), %xmm0, %xmm0
	vaddsd	8(%r13,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)
	addq	$1, %rax
	cmpq	%r9, %rax
	jl	.Lb_scalar

.Lb_done:
	# ------------------------------------------------------------
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1 .. n-2
	# ------------------------------------------------------------
	movl	$1, %eax		# i = 1
	cmpq	%r8, %rax
	jg	.La_tail

	.p2align	4
.La_vec:
	vmovupd	-8(%r14,%rax,8), %ymm0	# B[i-1 .. i+2]
	vaddpd	(%r14,%rax,8), %ymm0, %ymm0	# + B[i .. i+3]
	vaddpd	8(%r14,%rax,8), %ymm0, %ymm0	# + B[i+1 .. i+4]
	vdivpd	%ymm3, %ymm0, %ymm0	# / 3
	vmovupd	%ymm0, (%r13,%rax,8)	# A[i .. i+3]
	addq	$4, %rax
	cmpq	%r8, %rax
	jle	.La_vec

.La_tail:
	cmpq	%r9, %rax
	jge	.La_done

	.p2align	4
.La_scalar:
	vmovsd	-8(%r14,%rax,8), %xmm0
	vaddsd	(%r14,%rax,8), %xmm0, %xmm0
	vaddsd	8(%r14,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rax,8)
	addq	$1, %rax
	cmpq	%r9, %rax
	jl	.La_scalar

.La_done:
	subq	$1, %rbx
	jne	.Ltstep

.Lret:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
