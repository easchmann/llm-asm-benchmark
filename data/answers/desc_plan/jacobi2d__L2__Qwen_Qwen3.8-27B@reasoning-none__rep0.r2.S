	.file	"jacobi2d.s"
	.globl	jacobi2d
	.type	jacobi2d, @function

	.text
	.p2align 4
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

	# Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
	movq	%rdi, %r12      # r12 = tsteps
	movq	%rsi, %r15      # r15 = n
	movq	%rdx, %rbx      # rbx = A base
	movq	%rcx, %r11      # r11 = B base

	testq	%r12, %r12
	jz	.Ldone

	cmpl	$3, %r15
	jl	.Ldone

	# stride = n * 8
	movq	%r15, %rax
	salq	$3, %rax
	movq	%rax, %r9       # r9 = stride

	# ymm0 = 0.2 broadcast
	movq	$0x3FC999999999999A, %rax
	vmovq	%rax, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# max_row = n - 2
	movq	%r15, %rax
	subq	$2, %rax
	movq	%rax, %r13      # r13 = max_row (n-2)

	movq	$1, %r14        # r14 = i (current row), start at 1

.Louter_loop:
	# For each step (r12 iterations)
	# For each row i from 1 to n-2

.Lrow_loop:
	# r14 = i
	# Compute row pointers
	movq	%r14, %rax
	imulq	%r9, %rax      # rax = i * stride
	lea	(%rbx, %rax), %r10    # r10 = A_i
	lea	(%r11, %rax), %r8     # r8 = B_i

	# Compute A_im1 = A_i - stride
	movq	%r10, %rax
	subq	%r9, %rax
	movq	%rax, %rdx           # rdx = A_im1

	# Compute A_ip1 = A_i + stride
	movq	%r10, %rax
	addq	%r9, %rax
	movq	%rax, %rsi           # rsi = A_ip1

	# Compute B_im1 = B_i - stride
	movq	%r8, %rax
	subq	%r9, %rax
	movq	%rax, %rdi           # rdi = B_im1

	# Compute B_ip1 = B_i + stride
	movq	%r8, %rax
	addq	%r9, %rax
	movq	%rax, %rcx           # rcx = B_ip1

	# Now process row: compute B[i,j] from A for j=1..n-2, then A[i,j] from B for j=1..n-2
	movq	$1, %rax           # rax = j = 1
	movq	%r15, %r14
	subq	$2, %r14           # r14 = max_col = n-2

	# Column loop for computing B from A
.Lcol_loop_B_from_A:
	# j = rax, max_col = r14
	cmpq	%rax, %r14
	jg	.Lskip_B_from_A_done

	# Check if we can do a vector of 4
	movq	%rax, %r15
	addq	$3, %r15
	cmpq	%r15, %r14
	jg	.Lscalar_B_from_A

	# Vector: process 4 columns starting at j=rax
	movq	%rax, %r15
	salq	$3, %r15           # r15 = j * 8

	# Load center: A_i + j*8
	lea	(%r10, %r15), %r11
	vmovupd	(%r11), %ymm1

	# Load left: A_i + (j-1)*8
	movq	%r10, %r11
	addq	%r15, %r11
	subq	$8, %r11
	vmovupd	(%r11), %ymm2

	# Load right: A_i + (j+1)*8
	movq	%r10, %r11
	addq	%r15, %r11
	addq	$8, %r11
	vmovupd	(%r11), %ymm3

	# Load up: A_im1 + j*8
	lea	(%rdx, %r15), %r11
	vmovupd	(%r11), %ymm4

	# Load down: A_ip1 + j*8
	lea	(%rsi, %r15), %r11
	vmovupd	(%r11), %ymm5

	# Sum: ymm1 + ymm2 + ymm3 + ymm4 + ymm5
	vaddpd	%ymm2, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7

	# Multiply by 0.2
	vmulpd	%ymm0, %ymm7, %ymm7

	# Store to B_i + j*8
	lea	(%r8, %r15), %r11
	vmovupd	%ymm7, (%r11)

	# j += 4
	addq	$4, %rax
	jmp	.Lcol_loop_B_from_A

.Lscalar_B_from_A:
	# Scalar fallback for remaining columns
	cmpq	%rax, %r14
	jg	.Lskip_B_from_A_done

	# Process scalar: B[i,j] = 0.2*(A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
	movq	%rax, %r15
	salq	$3, %r15           # r15 = j * 8

	# Load center
	lea	(%r10, %r15), %r11
	vmovsd	(%r11), %xmm6

	# Load left
	lea	(%r10, %r15), %r11
	subq	$8, %r11
	vmovsd	(%r11), %xmm7

	# Add center + left
	vaddsd	%xmm6, %xmm7, %xmm7

	# Load right
	lea	(%r10, %r15), %r11
	addq	$8, %r11
	vmovsd	(%r11), %xmm6

	# Add + right
	vaddsd	%xmm7, %xmm6, %xmm7

	# Load up
	lea	(%rdx, %r15), %r11
	vmovsd	(%r11), %xmm6

	# Add + up
	vaddsd	%xmm7, %xmm6, %xmm7

	# Load down
	lea	(%rsi, %r15), %r11
	vmovsd	(%r11), %xmm6

	# Add + down
	vaddsd	%xmm7, %xmm6, %xmm7

	# Multiply by 0.2
	vmulpd	%ymm0, %ymm0, %ymm0  # This doesn't help. Let's use vmulsd with a scalar 0.2
	# Actually, let's just compute 0.2 as a scalar
	# We can use a temporary scalar constant
	movsd	$0x3FC999999999999A, %xmm6
	vmulsd	%xmm7, %xmm6, %xmm7

	# Store to B
	lea	(%r8, %r15), %r11
	vmovsd	%xmm7, (%r11)

	addq	$1, %rax
	jmp	.Lscalar_B_from_A

.Lskip_B_from_A_done:
	# Now compute A[i,j] from B for j=1..n-2
	movq	$1, %rax           # rax = j = 1

.Lcol_loop_A_from_B:
	# j = rax, max_col = r14
	cmpq	%rax, %r14
	jg	.Lskip_A_from_B_done

	# Check if we can do a vector of 4
	movq	%rax, %r15
	addq	$3, %r15
	cmpq	%r15, %r14
	jg	.Lscalar_A_from_B

	# Vector: process 4 columns starting at j=rax
	movq	%rax, %r15
	salq	$3, %r15           # r15 = j * 8

	# Load center: B_i + j*8
	lea	(%r8, %r15), %r11
	vmovupd	(%r11), %ymm1

	# Load left: B_i + (j-1)*8
	movq	%r8, %r11
	addq	%r15, %r11
	subq	$8, %r11
	vmovupd	(%r11), %ymm2

	# Load right: B_i + (j+1)*8
	movq	%r8, %r11
	addq	%r15, %r11
	addq	$8, %r11
	vmovupd	(%r11), %ymm3

	# Load up: B_im1 + j*8
	lea	(%rdi, %r15), %r11
	vmovupd	(%r11), %ymm4

	# Load down: B_ip1 + j*8
	lea	(%rcx, %r15), %r11
	vmovupd	(%r11), %ymm5

	# Sum: ymm1 + ymm2 + ymm3 + ymm4 + ymm5
	vaddpd	%ymm2, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7

	# Multiply by 0.2
	vmulpd	%ymm0, %ymm7, %ymm7

	# Store to A_i + j*8
	lea	(%r10, %r15), %r11
	vmovupd	%ymm7, (%r11)

	# j += 4
	addq	$4, %rax
	jmp	.Lcol_loop_A_from_B

.Lscalar_A_from_B:
	# Scalar fallback for remaining columns
	cmpq	%rax, %r14
	jg	.Lskip_A_from_B_done

	# Process scalar: A[i,j] = 0.2*(B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
	movq	%rax, %r15
	salq	$3, %r15           # r15 = j * 8

	# Load center
	lea	(%r8, %r15), %r11
	vmovsd	(%r11), %xmm6

	# Load left
	lea	(%r8, %r15), %r11
	subq	$8, %r11
	vmovsd	(%r11), %xmm7

	# Add center + left
	vaddsd	%xmm6, %xmm7, %xmm7

	# Load right
	lea	(%r8, %r15), %r11
	addq	$8, %r11
	vmovsd	(%r11), %xmm6

	# Add + right
	vaddsd	%xmm7, %xmm6, %xmm7

	# Load up
	lea	(%rdi, %r15), %r11
	vmovsd	(%r11), %xmm6

	# Add + up
	vaddsd	%xmm7, %xmm6, %xmm7

	# Load down
	lea	(%rcx, %r15), %r11
	vmovsd	(%r11), %xmm6

	# Add + down
	vaddsd	%xmm7, %xmm6, %xmm7

	# Multiply by 0.2
	movsd	$0x3FC999999999999A, %xmm6
	vmulsd	%xmm7, %xmm6, %xmm7

	# Store to A
	lea	(%r10, %r15), %r11
	vmovsd	%xmm7, (%r11)

	addq	$1, %rax
	jmp	.Lscalar_A_from_B

.Lskip_A_from_B_done:
	# End of row processing. Increment i.
	addq	$1, %r14
	cmpq	%r13, %r14
	jle	.Lrow_loop

	# End of all rows. Decrement tsteps and check if more steps needed.
	decq	%r12
	testq	%r12, %r12
	jnz	.Louter_loop

.Ldone:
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
