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

	# Load y from stack (9th argument)
	movq	16(%rbp), %r15

	# Save alpha (xmm0) and beta (xmm1) to xmm4 and xmm5
	movsd	%xmm0, %xmm4
	movsd	%xmm1, %xmm5

	# Map arguments to registers
	movq	%rdi, %rbx      # rbx = n
	movq	%rdx, %r12      # r12 = A
	movq	%rcx, %r13      # r13 = B
	movq	%r8,  %rdx      # rdx = tmp
	movq	%r9,  %r14      # r14 = x

	testq	%rbx, %rbx
	je	.Lend

	movq	$0, %rcx

.Louter:
	# Compute row offset: i * n * 8
	movq	%rcx, %rax
	imulq	%rbx, %rax
	leaq	(,%rax,8), %r8

	# Row pointers
	leaq	(%r12,%r8), %r10   # r10 = A + i*n*8
	leaq	(%r13,%r8), %r11   # r11 = B + i*n*8

	# tmp[i] and y[i] pointers
	leaq	(%rdx,%rcx,8), %r9   # r9 = tmp + i*8
	leaq	(%r15,%rcx,8), %rsi  # rsi = y + i*8

	# Initialize vector accumulators to zero
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	# Compute number of full 4-element chunks
	movq	$0, %rax
	movq	%rbx, %rdx
	shrq	$2, %rdx

.Lvec_loop:
	testq	%rdx, %rdx
	je	.Lvec_done

	# Offset = rax * 4 * 8 = rax * 32
	leaq	(,%rax,4), %r8       # r8 = rax * 4
	salq	$3, %r8               # r8 = rax * 32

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
	decq	%rdx
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm0 (tmp accumulator) to scalar
	vextractf128	$0, %ymm0, %xmm2
	vextractf128	$1, %ymm0, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vmovsd	%xmm3, %xmm6

	# Reduce ymm1 (y accumulator) to scalar
	vextractf128	$0, %ymm1, %xmm2
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vmovsd	%xmm3, %xmm7

	# Tail loop for remaining elements (n % 4 elements)
	movq	%rbx, %rax
	andq	$-4, %rax
	movq	%rax, %rcx

.Ltail:
	cmpq	%rbx, %rcx
	je	.Ltail_done

	# Pointers to A[i][rcx], B[i][rcx], x[rcx]
	leaq	(%r10,%rcx,8), %r8    # r8 = A + i*n*8 + rcx*8
	leaq	(%r11,%rcx,8), %rax   # rax = B + i*n*8 + rcx*8
	leaq	(%r14,%rcx,8), %r10   # r10 = x + rcx*8

	# Load x[rcx] into xmm0
	movsd	(%r10), %xmm0

	# tmp_acc += A[i][rcx] * x[rcx]
	movsd	(%r8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm6, %xmm6

	# y_acc += B[i][rcx] * x[rcx]
	movsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm7, %xmm7

	incq	%rcx
	jmp	.Ltail

.Ltail_done:
	# Store tmp[i] = t_acc
	vmovsd	%xmm6, (%r9)

	# y[i] = alpha * t_acc + beta * y_acc
	vmulsd	%xmm4, %xmm6, %xmm6   # alpha * t_acc
	vmulsd	%xmm5, %xmm7, %xmm7   # beta * y_acc
	vaddsd	%xmm7, %xmm6, %xmm6   # sum

	# Store y[i]
	vmovsd	%xmm6, (%rsi)

	# Next iteration
	incq	%rcx
	cmpq	%rbx, %rcx
	jl	.Louter

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
