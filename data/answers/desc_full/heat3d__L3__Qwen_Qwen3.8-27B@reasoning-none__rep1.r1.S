	.text
	.globl heat3d
	.type heat3d, @function
	.size heat3d, .-heat3d

heat3d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	# Save XMM0-11 for safety (we'll use up to xmm11)
	subq	$144, %rsp  # 18*8 = 144, plus some alignment

	movq	%rdi, %r12   # tsteps
	movq	%rsi, %r13   # n
	movq	%rdx, %r14   # A
	movq	%rcx, %r15   # B

	# n2 = n*n
	movq	%r13, %rax
	imulq	%r13, %rax
	movq	%rax, %r10

	# Save xmm registers
	movaps	%xmm0, -8(%rbp)
	movaps	%xmm1, -16(%rbp)
	movaps	%xmm2, -24(%rbp)
	movaps	%xmm3, -32(%rbp)
	movaps	%xmm4, -40(%rbp)
	movaps	%xmm5, -48(%rbp)
	movaps	%xmm6, -56(%rbp)
	movaps	%xmm7, -64(%rbp)
	movaps	%xmm8, -72(%rbp)
	movaps	%xmm9, -80(%rbp)
	movaps	%xmm10, -88(%rbp)
	movaps	%xmm11, -96(%rbp)

	# Load 0.125
	movsd	.LC0, %xmm0

	movq	%r12, %rcx
	cmpq	$0, %rcx
	jle	.Lepilogue

.Ltstep:
	# Phase 1: B[i,j,k] = A[i,j,k] + 0.125*(lap of A)
	movq	%r14, %rax   # src = A
	movq	%r15, %rbx   # dst = B

	movq	$1, %r11
.Li1:
	# i from 1 to n-2
	cmpq	%r13, %r11
	jge	.Ldone_i1
	# i <= n-2 means i+1 <= n-1 < n, so i < n-1
	movq	%r11, %rax
	incq	%rax
	cmpq	%r13, %rax
	jge	.Ldone_i1

	movq	$1, %r9
.Lj1:
	movq	%r9, %rax
	incq	%rax
	cmpq	%r13, %rax
	jge	.Ldone_j1

	movq	$1, %r8
.Lk1:
	movq	%r8, %rax
	incq	%rax
	cmpq	%r13, %rax
	jge	.Ldone_k1

	# linear index = (i*n + j)*n + k
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r9, %rax
	imulq	%r13, %rax
	addq	%r8, %rax
	movq	%rax, %rsi

	# center = A[idx]
	leaq	(%r14,%rsi,8), %r10
	movsd	(%r10), %xmm1

	# A(i-1,j,k) = A[idx - n]
	movq	%rsi, %rax
	subq	%r13, %rax
	leaq	(%r14,%rax,8), %r10
	movsd	(%r10), %xmm2

	# A(i+1,j,k) = A[idx + n]
	movq	%rsi, %rax
	addq	%r13, %rax
	leaq	(%r14,%rax,8), %r10
	movsd	(%r10), %xmm3

	# A(i,j-1,k) = A[idx - 1]
	movq	%rsi, %rax
	decq	%rax
	leaq	(%r14,%rax,8), %r10
	movsd	(%r10), %xmm4

	# A(i,j+1,k) = A[idx + 1]
	movq	%rsi, %rax
	incq	%rax
	leaq	(%r14,%rax,8), %r10
	movsd	(%r10), %xmm5

	# A(i,j,k-1) = A[idx - n2]
	movq	%rsi, %rax
	subq	%r10, %rax
	leaq	(%r14,%rax,8), %r10
	movsd	(%r10), %xmm6

	# A(i,j,k+1) = A[idx + n2]
	movq	%rsi, %rax
	addq	%r10, %rax
	leaq	(%r14,%rax,8), %r10
	movsd	(%r10), %xmm7

	# lap_i = A(i-1)+A(i+1) - 2*A(i)
	movsd	%xmm1, %xmm8
	addsd	%xmm1, %xmm8
	addsd	%xmm3, %xmm2
	subsd	%xmm8, %xmm2
	mulsd	%xmm0, %xmm2

	# lap_j = A(j-1)+A(j+1) - 2*A(i)
	addsd	%xmm5, %xmm4
	subsd	%xmm8, %xmm4
	mulsd	%xmm0, %xmm4

	# lap_k = A(k-1)+A(k+1) - 2*A(i)
	addsd	%xmm7, %xmm6
	subsd	%xmm8, %xmm6
	mulsd	%xmm0, %xmm6

	# result = center + lap_i*0.125 + lap_j*0.125 + lap_k*0.125
	addsd	%xmm2, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm6, %xmm1

	# Store to B[idx]
	leaq	(%rbx,%rsi,8), %r10
	movsd	%xmm1, (%r10)

.Ldone_k1:
	incl	%r8d
	jmp	.Lk1
.Ldone_j1:
	incl	%r9d
	jmp	.Lj1
.Ldone_i1:
	incl	%r11d
	jmp	.Li1

	# Phase 2: A[i,j,k] = B[i,j,k] + 0.125*(lap of B)
	movq	%r15, %rax   # src = B
	movq	%r14, %rbx   # dst = A

	movq	$1, %r11
.Li2:
	cmpq	%r13, %r11
	jge	.Ldone_i2
	movq	%r11, %rax
	incq	%rax
	cmpq	%r13, %rax
	jge	.Ldone_i2

	movq	$1, %r9
.Lj2:
	movq	%r9, %rax
	incq	%rax
	cmpq	%r13, %rax
	jge	.Ldone_j2

	movq	$1, %r8
.Lk2:
	movq	%r8, %rax
	incq	%rax
	cmpq	%r13, %rax
	jge	.Ldone_k2

	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r9, %rax
	imulq	%r13, %rax
	addq	%r8, %rax
	movq	%rax, %rsi

	leaq	(%rax,%rsi,8), %r10
	movsd	(%r10), %xmm1

	movq	%rsi, %rax
	subq	%r13, %rax
	leaq	(%r15,%rax,8), %r10
	movsd	(%r10), %xmm2

	movq	%rsi, %rax
	addq	%r13, %rax
	leaq	(%r15,%rax,8), %r10
	movsd	(%r10), %xmm3

	movq	%rsi, %rax
	decq	%rax
	leaq	(%r15,%rax,8), %r10
	movsd	(%r10), %xmm4

	movq	%rsi, %rax
	incq	%rax
	leaq	(%r15,%rax,8), %r10
	movsd	(%r10), %xmm5

	movq	%rsi, %rax
	subq	%r10, %rax
	leaq	(%r15,%rax,8), %r10
	movsd	(%r10), %xmm6

	movq	%rsi, %rax
	addq	%r10, %rax
	leaq	(%r15,%rax,8), %r10
	movsd	(%r10), %xmm7

	movsd	%xmm1, %xmm8
	addsd	%xmm1, %xmm8
	addsd	%xmm3, %xmm2
	subsd	%xmm8, %xmm2
	mulsd	%xmm0, %xmm2

	addsd	%xmm5, %xmm4
	subsd	%xmm8, %xmm4
	mulsd	%xmm0, %xmm4

	addsd	%xmm7, %xmm6
	subsd	%xmm8, %xmm6
	mulsd	%xmm0, %xmm6

	addsd	%xmm2, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm6, %xmm1

	leaq	(%rbx,%rsi,8), %r10
	movsd	%xmm1, (%r10)

.Ldone_k2:
	incl	%r8d
	jmp	.Lk2
.Ldone_j2:
	incl	%r9d
	jmp	.Lj2
.Ldone_i2:
	incl	%r11d
	jmp	.Li2

	decq	%rcx
	jg	.Ltstep

.Lepilogue:
	movaps	-8(%rbp), %xmm0
	movaps	-16(%rbp), %xmm1
	movaps	-24(%rbp), %xmm2
	movaps	-32(%rbp), %xmm3
	movaps	-40(%rbp), %xmm4
	movaps	-48(%rbp), %xmm5
	movaps	-56(%rbp), %xmm6
	movaps	-64(%rbp), %xmm7
	movaps	-72(%rbp), %xmm8
	movaps	-80(%rbp), %xmm9
	movaps	-88(%rbp), %xmm10
	movaps	-96(%rbp), %xmm11
	addq	$144, %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.align 8
.LC0:
	.long	0
	.long	0x3FC00000
