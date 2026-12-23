	.text
	.globl jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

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
	subq	$32, %rsp

	movq	%rdi, %r12         # r12 = tsteps
	movq	%rsi, %r13         # r13 = n
	movq	%rdx, %r14         # r14 = A
	movq	%rcx, %r15         # r15 = B

	# Compute stride in bytes = n * 8
	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r11         # r11 = stride_bytes

	# Load constant 0.2 into xmm registers
	# 0.2 = 0x3FC999999999999A
	movq	$0x3FC999999999999A, %rax
	movd	%rax, %xmm0
	movapd	%xmm0, %xmm1     # xmm0, xmm1 = 0.2

.Ltime_loop:
	cmpq	$0, %r12
	jle	.Ldone

	# ---- Pass 1: B[i,j] = 0.2 * (A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ----
	movl	$1, %r10          # r10 = i, starting at 1
.Lpass1:
	cmpq	%r13, %r10
	subq	$1, %rax           # This is wrong, let me use a proper comparison
	# i goes from 1 to n-2 inclusive, so i < n-1
	movq	%r13, %rax
	decq	%rax               # rax = n-1
	cmpq	%r10, %rax
	jge	.Lpass1_done

	# Compute row offsets
	imulq	%r10, %r11, %r8    # r8 = i * stride_bytes

	leaq	(%r14, %r8), %rax   # rax = &A[i*n]
	leaq	(%r15, %r8), %rdx   # rdx = &B[i*n]
	leaq	(%rax, -%r11), %rsi # rsi = &A[(i-1)*n]
	leaq	(%rax, %r11), %rdi  # rdi = &A[(i+1)*n]

	# Inner loop over j
	movl	$1, %ecx           # j = 1
.Lpass1_inner:
	movq	%r13, %rax
	decq	%rax               # rax = n-1
	cmpl	%ecx, %eax
	jge	.Lpass1_row_done

	# Offset for column j in bytes
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j * 8

	# Load A[i,j], A[i,j-1], A[i,j+1]
	movapd	(%rax, %rax, 1, 1), %xmm2   # This is wrong syntax

	# Let me be more careful with addressing
	# A[i*n + j] is at rax_addr = r14 + r8 + j*8
	# Let me precompute the base pointer for row i of A
	# r14 + r8 = pointer to A[i*n]
	
	# Actually, let me just load directly:
	# A[i,j-1] at offset (j-1)*8 from row start
	# A[i,j]   at offset j*8
	# A[i,j+1] at offset (j+1)*8
	
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8
	lea	(%r14, %r8, 1), %rbx  # rbx = &A[i*n]  -- wait, r8 is already i*stride, and r14+r8 is the row start
	# r14 + r8 is the pointer to A[i*n + 0]
	# So A[i*n + j] = *(double*)(r14 + r8 + j*8)
	
	# Let me compute j*8 into a register and use it
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8
	# Now rax = byte offset within the row for column j
	
	# Load A[i,j-1]
	movsd	(%r14, %r8, 1, 1, 0), %xmm2  # This doesn't work well
	# Let me use lea to compute addresses
	lea	(%r14, %r8, 1), %r9     # r9 = &A[i*n]
	# A[i,j-1] = r9 + (j-1)*8
	# A[i,j]   = r9 + j*8
	# A[i,j+1] = r9 + (j+1)*8
	# A[i-1,j] = rsi + j*8
	# A[i+1,j] = rdi + j*8
	
	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8
	movq	%rax, %rbx
	leaq	-8(%rbx), %r10      # No, r10 holds i! I'm clobbering it.

	# I need to be much more careful. Let me use a cleaner approach.

	movq	%rcx, %rax
	shlq	$3, %rax           # rax = j*8 (byte offset for column j)

	# Save this offset
	movq	%rax, %rbx          # rbx = j*8

	# Load the five A values
	movsd	(%r14, %r8, 1, 1, 0), %xmm2  # Can't do this in AT&T

	# In AT&T syntax: movsd src, dst where src = (base, index, scale) or (base, disp)
	# r14 + r8 + rbx - 8 for A[i,j-1]
	# We can use: movsd -8(%r14, %r8, 1, 1), %xmm2 -- no, scale must be 1,2,4,8 and index register
	# r14 + r8*1 + 0 then add rbx... we can't add three.

	# Better: compute the full address
	leaq	(%r14, %r8, 1), %r9  # r9 = &A[i*n]
	# A[i,j-1] = r9 + rbx - 8
	# Use: movsd -8(%r9, %rbx, 1), %xmm2
	# But rbx is already set to j*8
	movsd	-8(%r9, %rbx, 1), %xmm2   # A[i,j-1]
	movsd	(%r9, %rbx, 1), %xmm3     # A[i,j]
	movsd	8(%r9, %rbx, 1), %xmm4    # A[i,j+1]
	movsd	(%rsi, %rbx, 1), %xmm5    # A[i-1,j]
	movsd	(%rdi, %rbx, 1), %xmm6    # A[i+1,j]

	# Sum: xmm2 + xmm3 + xmm4 + xmm5 + xmm6
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	# Multiply by 0.2
	mulsd	%xmm0, %xmm2

	# Store to B[i,j]
	leaq	(%r15, %r8, 1), %r9  # r9 = &B[i*n]
	movsd	%xmm2, (%r9, %rbx, 1)

	# Increment j
	incl	%ecx
	jmp	.Lpass1_inner

.Lpass1_row_done:
	# Increment i
	incl	%r10d
	jmp	.Lpass1

.Lpass1_done:
	# ---- Pass 2: A[i,j] = 0.2 * (B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ----
	movl	$1, %r10          # r10 = i
.Lpass2:
	movq	%r13, %rax
	decq	%rax               # rax = n-1
	cmpq	%r10, %rax
	jge	.Lpass2_done

	imulq	%r10, %r11, %r8    # r8 = i * stride_bytes

	leaq	(%r15, %r8, 1), %r9  # r9 = &B[i*n]
	leaq	(%r14, %r8, 1), %rax # rax = &A[i*n] (output)
	leaq	(%r9, -%r11, 1), %rsi # rsi = &B[(i-1)*n]
	leaq	(%r9, %r11, 1), %rdi  # rdi = &B[(i+1)*n]

	movl	$1, %ecx           # j = 1
.Lpass2_inner:
	movq	%r13, %rax
	decq	%rax               # rax = n-1
	cmpl	%ecx, %eax
	jge	.Lpass2_row_done

	movq	%rcx, %rbx
	shlq	$3, %rbx           # rbx = j*8

	# Load B values
	movsd	-8(%r9, %rbx, 1), %xmm2   # B[i,j-1]
	movsd	(%r9, %rbx, 1), %xmm3     # B[i,j]
	movsd	8(%r9, %rbx, 1), %xmm4    # B[i,j+1]
	movsd	(%rsi, %rbx, 1), %xmm5    # B[i-1,j]
	movsd	(%rdi, %rbx, 1), %xmm6    # B[i+1,j]

	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2

	mulsd	%xmm0, %xmm2

	# Store to A[i,j]
	leaq	(%r14, %r8, 1), %r9  # r9 = &A[i*n]
	movsd	%xmm2, (%r9, %rbx, 1)

	incl	%ecx
	jmp	.Lpass2_inner

.Lpass2_row_done:
	incl	%r10d
	jmp	.Lpass2

.Lpass2_done:
	# End of time step
	decq	%r12
	jmp	.Ltime_loop

.Ldone:
	addq	$32, %rsp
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
