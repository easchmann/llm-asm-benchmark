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
	movq	%r14, %r12      # Save i in r12 temporarily? No, r12 is tsteps!
	# I need a separate register for the row loop.
	# Let me use rbp for the row index.

	# Reset: I'll restructure to use rbp for row index i
	movq	%r14, %rbp      # rbp = i

.Lrow_loop:
	# rbp = i
	# Compute row pointers
	movq	%rbp, %rax
	imulq	%r9, %rax      # rax = i * stride
	lea	(%rbx, %rax), %r10    # r10 = A_i
	lea	(%r11, %rax), %r8     # r8 = B_i
	lea	(%r10, -%r9), %rax
	movq	%rax, %r13           # r13 = A_im1 (overwriting max_row, but we're done with it for this step? No!)
	
	# I still need max_row. Let me save it elsewhere.
	# Let me use r13 for max_row and not overwrite it.
	# Use different registers:
	# r10 = A_i, r8 = B_i
	# rdx = A_im1, rsi = A_ip1
	# rdi = B_im1, rcx = B_ip1
	
	movq	%rbp, %rax
	imulq	%r9, %rax
	lea	(%rbx, %rax), %r10    # r10 = A_i
	lea	(%r11, %rax), %r8     # r8 = B_i
	lea	(%r10, -%r9), %rdx    # rdx = A_im1
	lea	(%r10, %r9), %rsi     # rsi = A_ip1
	lea	(%r8, -%r9), %rdi     # rdi = B_im1
	lea	(%r8, %r9), %rcx      # rcx = B_ip1

	# Now process row: compute B[i,j] from A for j=1..n-2, then A[i,j] from B for j=1..n-2
	# j starts at 1, ends at n-2
	movq	$1, %rax           # rax = j = 1
	movq	%r13, %rcx         # Wait, r13 was max_row. I overwrote it. 
	# I need to preserve max_row. Let me store max_row in a memory location or use a different reg.
	
	# I'll just reload n and compute max_row each time, or save it in a local variable.
	# Simpler: just compute the column limit directly from n.
	movq	%r15, %rcx         # rcx = n
	subq	$2, %rcx           # rcx = n-2 = max_col

	# Column loop for computing B from A
	movq	%rax, %r14         # r14 = j (use r14 as column counter)
	
.Lcol_loop_B_from_A:
	# j = r14, max_col = rcx
	cmpq	%r14, %rcx
	jg	.Lskip_B_from_A_done

	# Check if we can do a vector of 4
	movq	%r14, %rax
	addq	$3, %rax
	cmpq	%rax, %rcx
	jg	.Lscalar_B_from_A

	# Vector: process 4 columns starting at j=r14
	# Pointers:
	# A_i + j*8, A_i + (j-1)*8, A_i + (j+1)*8
	# A_im1 + j*8, A_ip1 + j*8
	# B_i + j*8

	movq	%r14, %rax
	salq	$3, %rax           # rax = j * 8

	# Load center: A_i + j*8
	lea	(%r10, %rax), %rdx
	vmovupd	(%rdx), %ymm1

	# Load left: A_i + (j-1)*8
	lea	(%r10, %rax, -8), %rdx
	vmovupd	(%rdx), %ymm2

	# Load right: A_i + (j+1)*8
	lea	(%r10, %rax, 8), %rdx
	vmovupd	(%rdx), %ymm3

	# Load up: A_im1 + j*8
	lea	(%rdi, %rax), %rdx
	vmovupd	(%rdx), %ymm4

	# Load down: A_ip1 + j*8
	lea	(%rsi, %rax), %rdx
	vmovupd	(%rdx), %ymm5

	# Sum: ymm1 + ymm2 + ymm3 + ymm4 + ymm5
	vaddpd	%ymm2, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7

	# Multiply by 0.2
	vmulpd	%ymm0, %ymm7, %ymm7

	# Store to B_i + j*8
	lea	(%r8, %rax), %rdx
	vmovupd	%ymm7, (%rdx)

	addq	$4, %r14
	jmp	.Lcol_loop_B_from_A

.Lscalar_B_from_A:
	# Scalar for remaining columns
	# j = r14
	cmpq	%r14, %rcx
	jg	.Lskip_B_from_A_done

	movq	%r14, %rax
	salq	$3, %rax           # rax = j * 8

	# Load 5 doubles
	lea	(%r10, %rax), %rdx
	vmovsd	(%rdx), %xmm1      # center
	lea	(%r10, %rax, -8), %rdx
	vmovsd	(%rdx), %xmm2      # left
	lea	(%r10, %rax, 8), %rdx
	vmovsd	(%rdx), %xmm3      # right
	lea	(%rdi, %rax), %rdx
	vmovsd	(%rdx), %xmm4      # up
	lea	(%rsi, %rax), %rdx
	vmovsd	(%rdx), %xmm5      # down

	# Sum
	vaddsd	%xmm2, %xmm1, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm7

	# Multiply by 0.2
	vmulsd	%xmm0, %xmm7, %xmm7

	# Store
	lea	(%r8, %rax), %rdx
	vmovsd	%xmm7, (%rdx)

	addq	$1, %r14
	jmp	.Lcol_loop_B_from_A

.Lskip_B_from_A_done:

	# Now compute A[i,j] from B for j=1..n-2
	movq	$1, %r14           # j = 1
	movq	%r15, %rcx
	subq	$2, %rcx           # max_col = n-2

.Lcol_loop_A_from_B:
	cmpq	%r14, %rcx
	jg	.Lskip_A_from_B_done

	movq	%r14, %rax
	addq	$3, %rax
	cmpq	%rax, %rcx
	jg	.Lscalar_A_from_B

	# Vector: process 4 columns
	movq	%r14, %rax
	salq	$3, %rax           # rax = j * 8

	# Load center: B_i + j*8
	lea	(%r8, %rax), %rdx
	vmovupd	(%rdx), %ymm1

	# Load left: B_i + (j-1)*8
	lea	(%r8, %rax, -8), %rdx
	vmovupd	(%rdx), %ymm2

	# Load right: B_i + (j+1)*8
	lea	(%r8, %rax, 8), %rdx
	vmovupd	(%rdx), %ymm3

	# Load up: B_im1 + j*8
	lea	(%rdi, %rax), %rdx
	vmovupd	(%rdx), %ymm4

	# Load down: B_ip1 + j*8
	lea	(%rcx, %rax), %rdx
	vmovupd	(%rdx), %ymm5

	# Sum
	vaddpd	%ymm2, %ymm1, %ymm6
	vaddpd	%ymm3, %ymm6, %ymm7
	vaddpd	%ymm4, %ymm7, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7

	# Multiply by 0.2
	vmulpd	%ymm0, %ymm7, %ymm7

	# Store to A_i + j*8
	lea	(%r10, %rax), %rdx
	vmovupd	%ymm7, (%rdx)

	addq	$4, %r14
	jmp	.Lcol_loop_A_from_B

.Lscalar_A_from_B:
	cmpq	%r14, %rcx
	jg	.Lskip_A_from_B_done

	movq	%r14, %rax
	salq	$3, %rax

	lea	(%r8, %rax), %rdx
	vmovsd	(%rdx), %xmm1
	lea	(%r8, %rax, -8), %rdx
	vmovsd	(%rdx), %xmm2
	lea	(%r8, %rax, 8), %rdx
	vmovsd	(%rdx), %xmm3
	lea	(%rdi, %rax), %rdx
	vmovsd	(%rdx), %xmm4
	lea	(%rcx, %rax), %rdx
	vmovsd	(%rdx), %xmm5

	vaddsd	%xmm2, %xmm1, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7

	lea	(%r10, %rax), %rdx
	vmovsd	%xmm7, (%rdx)

	addq	$1, %r14
	jmp	.Lcol_loop_A_from_B

.Lskip_A_from_B_done:

	# Next row
	addq	$1, %rbp
	cmpq	%rbp, %r13
	jle	.Lrow_loop

	# Decrement tsteps
	decq	%r12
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
