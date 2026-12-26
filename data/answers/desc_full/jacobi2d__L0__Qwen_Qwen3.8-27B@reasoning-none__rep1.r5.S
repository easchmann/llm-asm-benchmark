	.text
	.globl jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$8, %rsp          # align stack to 16 bytes

	movq	%rdi, %r12        # r12 = tsteps
	movq	%rsi, %r13        # r13 = n
	movq	%rdx, %r14        # r14 = A
	movq	%rcx, %r15        # r15 = B

	# stride_bytes = n * 8
	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %rbx        # rbx = n * 8 (stride in bytes)

	# Load constant 0.2 into xmm0
	# 0.2 as double = 0x3FC999999999999A
	movq	$0x3FC999999999999A, %rax
	movq	%rax, %xmm0

	# n_minus_1 = n - 1 (for loop bounds: i and j go from 1 to n-2, i.e., < n-1)
	movq	%r13, %rax
	decq	%rax
	movq	%rax, %r11        # r11 = n - 1

.Ltime_loop:
	cmpq	$0, %r12
	jle	.Ldone

	# ---- Pass 1: B[i,j] = 0.2 * (A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ----
	movl	$1, %eax           # i = 1
.Lpass1:
	cmpl	%r11d, %eax
	jge	.Lpass1_done

	# r10 = i * stride_bytes
	movq	%rax, %r10
	imulq	%rbx, %r10      # r10 = i * (n*8)

	# r8 = &A[i*n]
	leaq	(%r14, %r10, 1), %r8
	# r9 = &B[i*n]
	leaq	(%r15, %r10, 1), %r9
	# rax = &A[(i-1)*n]
	movq	%r8, %rax
	subq	%rbx, %rax
	# rcx = &A[(i+1)*n]
	movq	%r8, %rcx
	addq	%rbx, %rcx

	# Inner loop: j from 1 to n-2
	movl	$1, %ecx
.Lpass1_inner:
	cmpl	%r11d, %ecx
	jge	.Lpass1_row_done

	# j*8 offset in r11
	movq	%rcx, %r11
	shlq	$3, %r11           # r11 = j*8

	# Load 5 values from A:
	movsd	-8(%r8, %r11, 1), %xmm2   # A[i,j-1]
	movsd	(%r8, %r11, 1), %xmm3     # A[i,j]
	movsd	8(%r8, %r11, 1), %xmm4    # A[i,j+1]
	movsd	(%rax, %r11, 1), %xmm5    # A[i-1,j]
	movsd	(%rcx, %r11, 1), %xmm6    # A[i+1,j]

	# Sum
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	# Multiply by 0.2
	mulsd	%xmm0, %xmm2

	# Store to B[i,j]
	movsd	%xmm2, (%r9, %r11, 1)

	incl	%ecx
	jmp	.Lpass1_inner

.Lpass1_row_done:
	incl	%eax
	jmp	.Lpass1

.Lpass1_done:
	# ---- Pass 2: A[i,j] = 0.2 * (B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ----
	# Reload A and B base pointers
	movq	%rdx, %r14        # r14 = A (destination)
	movq	%rcx, %r15        # r15 = B (source)

	movl	$1, %eax
.Lpass2:
	cmpl	%r11d, %eax
	jge	.Lpass2_done

	# r10 = i * stride_bytes
	movq	%rax, %r10
	imulq	%rbx, %r10      # r10 = i * (n*8)

	# r8 = &B[i*n] (source)
	leaq	(%r15, %r10, 1), %r8
	# r9 = &A[i*n] (destination)
	leaq	(%r14, %r10, 1), %r9
	# rax = &B[(i-1)*n]
	movq	%r8, %rax
	subq	%rbx, %rax
	# rcx = &B[(i+1)*n]
	movq	%r8, %rcx
	addq	%rbx, %rcx

	# Inner loop: j from 1 to n-2
	movl	$1, %ecx
.Lpass2_inner:
	cmpl	%r11d, %ecx
	jge	.Lpass2_row_done

	# j*8 offset in r11
	movq	%rcx, %r11
	shlq	$3, %r11           # r11 = j*8

	# Load 5 values from B:
	movsd	-8(%r8, %r11, 1), %xmm2   # B[i,j-1]
	movsd	(%r8, %r11, 1), %xmm3     # B[i,j]
	movsd	8(%r8, %r11, 1), %xmm4    # B[i,j+1]
	movsd	(%rax, %r11, 1), %xmm5    # B[i-1,j]
	movsd	(%rcx, %r11, 1), %xmm6    # B[i+1,j]

	# Sum
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	# Multiply by 0.2
	mulsd	%xmm0, %xmm2

	# Store to A[i,j]
	movsd	%xmm2, (%r9, %r11, 1)

	incl	%ecx
	jmp	.Lpass2_inner

.Lpass2_row_done:
	incl	%eax
	jmp	.Lpass2

.Lpass2_done:
	# End of one time step
	decq	%r12
	jmp	.Ltime_loop

.Ldone:
	addq	$8, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
