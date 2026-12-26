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
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp          # align to 16 bytes (8 from push of r11 + 8 from subq)

	movq	%rdi, %r12        # r12 = tsteps
	movq	%rsi, %r13        # r13 = n
	movq	%rdx, %r14        # r14 = A
	movq	%rcx, %r15        # r15 = B

	# stride_bytes = n * 8
	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r11        # r11 = n * 8 (stride in bytes)

	# Load constant 0.2 into xmm0
	# 0.2 as double = 0x3FC999999999999A
	movq	$0x3FC999999999999A, %rax
	movd	%rax, %xmm0

	# Compute n_minus_1
	movq	%r13, %rax
	decq	%rax
	movq	%rax, %r9          # r9 = n - 1

.Ltime_loop:
	cmpq	$0, %r12
	jle	.Ldone

	# ---- Pass 1: B[i,j] = 0.2 * (A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ----
	movl	$1, %eax           # i = 1
.Lpass1:
	cmpl	%r9d, %eax
	jge	.Lpass1_done

	# r8 = i * stride_bytes
	imulq	%r11, %rax, %r8    # r8 = i * (n*8)

	# r10 = &A[i*n] = r14 + r8
	leaq	(%r14, %r8, 1), %r10
	# rbx = &A[(i-1)*n] = r10 - r11
	leaq	-8(%r10), %rax
	subq	%r11, %rax
	leaq	(%rax), %rbx        # rbx = r10 - r11
	# r8 = &A[(i+1)*n] = r10 + r11
	leaq	(%r10, %r11, 1), %r8
	# r9 = &B[i*n] = r15 + r8_offset (i*r11)
	# We need i*r11 which is the offset from A base to A[i*n]
	# r10 = r14 + i*r11, so i*r11 = r10 - r14
	# But we can just use: leaq (%r15, %r8_offset, 1) where r8_offset = i*r11
	# Actually r8 was i*r11 before we overwrote it. Let me recompute or save.
	# Let me restructure: save i*r11 in a temp.
	
	# Let me redo this section more carefully:
	# r8 = i * r11 (computed above)
	# r10 = &A[i*n] = r14 + r8
	# We need:
	#   &A[(i-1)*n] = r14 + (r8 - r11) = r10 - r11
	#   &A[(i+1)*n] = r14 + (r8 + r11) = r10 + r11
	#   &B[i*n]     = r15 + r8
	# Let me compute all four pointers:
	
	# Redo:
	imulq	%r11, %rax, %r8    # r8 = i * r11
	leaq	(%r14, %r8, 1), %r10   # r10 = &A[i*n]
	leaq	(%r15, %r8, 1), %r9    # r9  = &B[i*n]
	# &A[(i-1)*n] = r10 - r11
	leaq	-8(%r10), %rax
	subq	%r11, %rax
	movq	%rax, %rbx            # rbx = &A[(i-1)*n]
	# &A[(i+1)*n] = r10 + r11
	leaq	(%r10, %r11, 1), %r8   # r8  = &A[(i+1)*n]
	
	# Now:
	# r10 = &A[i*n]
	# rbx = &A[(i-1)*n]
	# r8  = &A[(i+1)*n]
	# r9  = &B[i*n]
	# r11 = stride
	# r14 = A, r15 = B, r12 = tsteps, r13 = n

	# Inner loop: j from 1 to n-2
	movl	$1, %ecx
.Lpass1_inner:
	# Check j < n-1
	cmpl	%r13d, %ecx
	jge	.Lpass1_row_done
	cmpl	$2, %ecx
	je	.Lpass1_row_done  # if j == 2 and n-1 == 2, we're done (but n>=3 so n-1>=2, and j goes to n-2)
	# Actually, j goes from 1 to n-2 inclusive. So j < n-1.
	# n-1 = r13 - 1. Let me compare j with n-1.
	# If j >= n-1, exit.
	# Let me just use: if ecx >= r13-1, exit.
	# Compute n-1 in a temp register.
	movl	%r13d, %r10d
	decl	%r10d
	cmpl	%r10d, %ecx
	jge	.Lpass1_row_done

	# j*8 offset
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8

	# Load 5 values from A:
	# A[i,j-1] = r10 + j*8 - 8
	# A[i,j]   = r10 + j*8
	# A[i,j+1] = r10 + j*8 + 8
	# A[i-1,j] = rbx + j*8
	# A[i+1,j] = r8  + j*8

	movsd	-8(%r10, %rax, 1), %xmm2   # A[i,j-1]
	movsd	(%r10, %rax, 1), %xmm3     # A[i,j]
	movsd	8(%r10, %rax, 1), %xmm4    # A[i,j+1]
	movsd	(%rbx, %rax, 1), %xmm5     # A[i-1,j]
	movsd	(%r8, %rax, 1), %xmm6      # A[i+1,j]

	# Sum
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	# Multiply by 0.2
	mulsd	%xmm0, %xmm2

	# Store to B[i,j]
	movsd	%xmm2, (%r9, %rax, 1)

	incl	%ecx
	jmp	.Lpass1_inner

.Lpass1_row_done:
	incl	%eax
	jmp	.Lpass1

.Lpass1_done:
	# ---- Pass 2: A[i,j] = 0.2 * (B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ----
	movl	$1, %eax
.Lpass2:
	cmpl	%r9d, %eax
	jge	.Lpass2_done

	# r8 = i * stride_bytes
	imulq	%r11, %rax, %r8    # r8 = i * (n*8)

	# r10 = &B[i*n] = r15 + r8
	leaq	(%r15, %r8, 1), %r10
	# r9 = &A[i*n] = r14 + r8 (output)
	leaq	(%r14, %r8, 1), %r9
	# &B[(i-1)*n] = r10 - r11
	leaq	-8(%r10), %rax
	subq	%r11, %rax
	movq	%rax, %rbx            # rbx = &B[(i-1)*n]
	# &B[(i+1)*n] = r10 + r11
	leaq	(%r10, %r11, 1), %r8   # r8  = &B[(i+1)*n]
	
	# Now:
	# r10 = &B[i*n]
	# rbx = &B[(i-1)*n]
	# r8  = &B[(i+1)*n]
	# r9  = &A[i*n] (output)
	# r11 = stride
	# r14 = A, r15 = B, r12 = tsteps, r13 = n

	# Inner loop: j from 1 to n-2
	movl	$1, %ecx
.Lpass2_inner:
	# Check j < n-1
	movl	%r13d, %r10d
	decl	%r10d
	cmpl	%r10d, %ecx
	jge	.Lpass2_row_done

	# j*8 offset
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8

	# Load 5 values from B:
	# B[i,j-1] = r10 + j*8 - 8
	# B[i,j]   = r10 + j*8
	# B[i,j+1] = r10 + j*8 + 8
	# B[i-1,j] = rbx + j*8
	# B[i+1,j] = r8  + j*8

	movsd	-8(%r10, %rax, 1), %xmm2   # B[i,j-1]
	movsd	(%r10, %rax, 1), %xmm3     # B[i,j]
	movsd	8(%r10, %rax, 1), %xmm4    # B[i,j+1]
	movsd	(%rbx, %rax, 1), %xmm5     # B[i-1,j]
	movsd	(%r8, %rax, 1), %xmm6      # B[i+1,j]

	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	mulsd	%xmm0, %xmm2

	movsd	%xmm2, (%r9, %rax, 1)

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
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
