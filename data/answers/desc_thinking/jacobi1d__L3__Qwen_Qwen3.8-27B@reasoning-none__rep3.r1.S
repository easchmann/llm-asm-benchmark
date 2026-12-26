	.text
	.globl jacobi1d
	.type jacobi1d, @function

	.section .rodata
	.align 8
.Lconst_one_third:
	.quad	0x3FD5555555555555	# 1/3 as IEEE 754 double

	.text

jacobi1d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	movq	%rdi, %r15	# tsteps
	movq	%rsi, %r14	# n
	movq	%rdx, %r13	# A
	movq	%rcx, %r12	# B

	movsd	.Lconst_one_third(%rip), %xmm0

	# Check if tsteps <= 0 or n <= 2, then done
	cmpq	$0, %r15
	jle	.Ldone
	cmpq	$3, %r14
	jl	.Ldone

	movq	%r15, %r11	# r11 = tsteps (outer loop counter)

.Louter:
	# --- Update B[1..n-2] from A ---
	movq	$1, %rbx		# i = 1
	movq	%r14, %r10
	subq	$2, %r10		# r10 = n-2 (max i)

	cmpq	%r10, %rbx
	jg	.Lskip_B_loop

.LB_loop:
	# i is in %rbx
	# Load A[i-1], A[i], A[i+1]
	leaq	-8(%r13, %rbx, 8), %r8	# &A[i-1]
	movapd	(%r8), %xmm1

	leaq	(%r13, %rbx, 8), %r8	# &A[i]
	movapd	(%r8), %xmm2

	leaq	8(%r13, %rbx, 8), %r8	# &A[i+1]
	movapd	(%r8), %xmm3

	# Compute (A[i-1] + A[i] + A[i+1]) / 3
	movapd	%xmm1, %xmm4
	addpd	%xmm2, %xmm4
	addpd	%xmm3, %xmm4
	mulpd	%xmm0, %xmm4

	# Store to B[i]
	leaq	(%r12, %rbx, 8), %r8	# &B[i]
	movapd	%xmm4, (%r8)

	addq	$1, %rbx
	cmpq	%r10, %rbx
	jle	.LB_loop

.Lskip_B_loop:

	# --- Update A[1..n-2] from B ---
	movq	$1, %rbx		# i = 1
	movq	%r14, %r10
	subq	$2, %r10		# r10 = n-2

	cmpq	%r10, %rbx
	jg	.Lskip_A_loop

.LA_loop:
	# i is in %rbx
	# Load B[i-1], B[i], B[i+1]
	leaq	-8(%r12, %rbx, 8), %r8	# &B[i-1]
	movapd	(%r8), %xmm1

	leaq	(%r12, %rbx, 8), %r8	# &B[i]
	movapd	(%r8), %xmm2

	leaq	8(%r12, %rbx, 8), %r8	# &B[i+1]
	movapd	(%r8), %xmm3

	# Compute (B[i-1] + B[i] + B[i+1]) / 3
	movapd	%xmm1, %xmm4
	addpd	%xmm2, %xmm4
	addpd	%xmm3, %xmm4
	mulpd	%xmm0, %xmm4

	# Store to A[i]
	leaq	(%r13, %rbx, 8), %r8	# &A[i]
	movapd	%xmm4, (%r8)

	addq	$1, %rbx
	cmpq	%r10, %rbx
	jle	.LA_loop

.Lskip_A_loop:

	subq	$1, %r11
	jg	.Louter

.Ldone:
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size jacobi1d, .-jacobi1d
