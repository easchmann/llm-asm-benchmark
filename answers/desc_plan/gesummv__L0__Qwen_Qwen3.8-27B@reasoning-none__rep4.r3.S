	.text
	.globl gesummv
	.p2align 4

gesummv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp          # ensure 16-byte stack alignment for AVX loads

	# Load y from stack (8th argument, at [rbp+16])
	movq	16(%rbp), %r15

	# Save alpha (xmm0) and beta (xmm1) to xmm6 and xmm7
	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7

	# Map arguments to callee-saved registers
	movq	%rdi, %rbx      # rbx = n
	movq	%rdx, %r12      # r12 = A
	movq	%rcx, %r13      # r13 = B
	movq	%r8,  %rdx      # rdx = tmp
	movq	%r9,  %r14      # r14 = x

	testq	%rbx, %rbx
	je	.Lend

	movq	$0, %rax          # i = 0

.Louter:
	# Compute row offset: i * n (in elements)
	movq	%rax, %r8
	imulq	%rbx, %r8

	# Row pointers: A + i*n*8, B + i*n*8
	leaq	(%r12,%r8,8), %r10   # r10 = A row base
	leaq	(%r13,%r8,8), %r11   # r11 = B row base

	# tmp[i] and y[i] pointers
	leaq	(%rdx,%rax,8), %r9   # r9 = tmp + i*8
	leaq	(%r15,%rax,8), %rsi  # rsi = y + i*8

	# Initialize vector accumulators to zero
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	# Compute number of full 4-element chunks
	movq	%rbx, %rcx
	shrq	$2, %rcx

	# j_index in elements = rax * 4
	movq	$0, %rax

.Lvec_loop:
	testq	%rcx, %rcx
	je	.Lvec_done

	# Offset in bytes = j_index * 8 = (rax*4)*8 = rax*32
	movq	%rax, %r8
	salq	$5, %r8            # r8 = rax * 32

	# Load 4 doubles from A, B, x
	vmovupd	(%r10,%r8), %ymm2
	vmovupd	(%r11,%r8), %ymm3
	vmovupd	(%r14,%r8), %ymm4

	# Compute products and accumulate
	vmulpd	%ymm2, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm3, %ymm4, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	incq	%rax
	decq	%rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm0 (tmp accumulator) to scalar
	vextractf128	$0, %ymm0, %xmm2
	vextractf128	$1, %ymm0, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	movsd	%xmm3, %xmm2

	# Reduce ymm1 (y accumulator) to scalar
	vextractf128	$0, %ymm1, %xmm3
	vextractf128	$1, %ymm1, %xmm4
	vaddpd	%xmm3, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	movsd	%xmm4, %xmm3

	# Tail loop for remaining elements (n % 4 elements)
	movq	%rbx, %rax
	andq	$-4, %rax
	movq	%rax, %rcx          # rcx = n - (n % 4), starting index for tail

.Ltail:
	cmpq	%rbx, %rcx
	je	.Ltail_done

	# Pointers to A[i][rcx], B[i][rcx], x[rcx]
	leaq	(%r10,%rcx,8), %r8    # A[i][rcx]
	leaq	(%r11,%rcx,8), %r10   # B[i][rcx]
	leaq	(%r14,%rcx,8), %r11   # x[rcx]

	# Load x[rcx] into xmm0
	movsd	(%r11), %xmm0

	# tmp_acc += A[i][rcx] * x[rcx]
	movsd	(%r8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	# y_acc += B[i][rcx] * x[rcx]
	movsd	(%r10), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	incq	%rcx
	jmp	.Ltail

.Ltail_done:
	# Store tmp[i] = t_acc
	movsd	%xmm2, (%r9)

	# y[i] = alpha * t_acc + beta * y_acc
	vmulsd	%xmm6, %xmm2, %xmm2   # alpha * t_acc
	vmulsd	%xmm7, %xmm3, %xmm3   # beta * y_acc
	vaddsd	%xmm3, %xmm2, %xmm2   # sum

	# Store y[i]
	movsd	%xmm2, (%rsi)

	# Next iteration
	incq	%rax
	cmpq	%rbx, %rax
	jl	.Louter

.Lend:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
