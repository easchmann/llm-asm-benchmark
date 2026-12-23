	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# System V x86-64:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	jacobi1d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	movq	%rdi, %r12     # tsteps
	movq	%rsi, %r13     # n
	movq	%rdx, %r14     # A
	movq	%rcx, %r15     # B

	# If tsteps is 0, return
	cmpq	$0, %r12
	jle	.L_done

	# Preload 1/3.0 into ymm0
	# 0.333333333333333314829616256247390992939472198486328125
	movq	$0x3FD5555555555555, %rax
	movq	%rax, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Compute number of interior elements and split into vector/scalar
	# n_int = n - 2
	subq	$2, %r13        # r13 = n_int

	# vec_count = n_int / 8
	movq	%r13, %r14
	shrq	$3, %r14        # r14 = n_int / 8 (will be overwritten, so use rbx for n_int)
	movq	%r13, %rbx      # rbx = n_int (save it)

	# We need:
	# vec_count = n_int / 8
	# rem = n_int % 8
	movq	%rbx, %r14
	shrq	$3, %r14        # r14 = vec_count
	movq	%rbx, %r15
	andq	$7, %r15        # r15 = rem

	# But we need to save A and B. They are in r14, r15. Let's use different regs.
	# Let's restructure:
	# r12 = tsteps
	# r13 = n
	# r14 = A
	# r15 = B
	# rbx = n_int
	# r14 is A, can't use. Let's use rax, rcx, rdx, r8, r9, r10, r11 for loops.

.L_outer_loop:
	# Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i=1..n-2

	# Vector loop
	movq	%r14, %rsi      # &A[0]
	leaq	8(%r14), %rdi   # &A[1]
	leaq	16(%r14), %r8   # &A[2]
	leaq	8(%r15), %r9    # &B[1]

	movq	%rbx, %rax
	shrq	$3, %rax        # rax = vec_count

	movq	%rbx, %rcx
	andq	$7, %rcx        # rcx = rem

.L_vec1:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdi), %ymm2
	vmovupd	(%r8), %ymm3
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r9)

	addq	$64, %rsi
	addq	$64, %rdi
	addq	$64, %r8
	addq	$64, %r9

	decq	%rax
	jnz	.L_vec1

.L_scalar1:
	cmpq	$0, %rcx
	jle	.L_pass2

	movsd	(%rsi), %xmm1
	movsd	(%rdi), %xmm2
	movsd	(%r8), %xmm3
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r9)

	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %r8
	addq	$8, %r9

	decq	%rcx
	jg	.L_scalar1

.L_pass2:
	# Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i=1..n-2

	movq	%r15, %rsi      # &B[0]
	leaq	8(%r15), %rdi   # &B[1]
	leaq	16(%r15), %r8   # &B[2]
	leaq	8(%r14), %r9    # &A[1]

	movq	%rbx, %rax
	shrq	$3, %rax        # rax = vec_count

	movq	%rbx, %rcx
	andq	$7, %rcx        # rcx = rem

.L_vec2:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdi), %ymm2
	vmovupd	(%r8), %ymm3
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r9)

	addq	$64, %rsi
	addq	$64, %rdi
	addq	$64, %r8
	addq	$64, %r9

	decq	%rax
	jnz	.L_vec2

.L_scalar2:
	cmpq	$0, %rcx
	jle	.L_end_outer

	movsd	(%rsi), %xmm1
	movsd	(%rdi), %xmm2
	movsd	(%r8), %xmm3
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r9)

	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %r8
	addq	$8, %r9

	decq	%rcx
	jg	.L_scalar2

.L_end_outer:
	decq	%r12
	jnz	.L_outer_loop

.L_done:
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.section	.note.GNU-stack, "", @progbits
