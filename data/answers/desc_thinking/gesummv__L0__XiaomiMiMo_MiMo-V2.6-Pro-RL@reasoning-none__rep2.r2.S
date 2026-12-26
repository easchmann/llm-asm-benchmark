	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	endbr64

	// Save callee-saved registers: rsp decreases by 48
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	// On entry to function, 8(%rsp)=x, 16(%rsp)=y (before pushes).
	// After 6 pushes: 8+48=56(%rsp)=x, 16+48=64(%rsp)=y
	movq	56(%rsp), %r10			// x
	movq	64(%rsp), %r11			// y

	// n in %rdi (already long), alpha in %xmm0, beta in %xmm1
	// A in %rcx, B in %r8, tmp in %r9, x in %r10, y in %r11

	vbroadcastsd %xmm0, %ymm2		// alpha broadcast
	vbroadcastsd %xmm1, %ymm3		// beta broadcast

	movq	%rcx, %rbp			// A base
	movq	%r8,  %rbx			// B base
	movq	%r9,  %r12			// tmp base
	movq	%r10, %r13			// x base
	movq	%r11, %r14			// y base

	xorl	%r15d, %r15d			// i = 0

.Lrow:
	// row_i_A = A + (i*n)*8, row_i_B = B + (i*n)*8
	movq	%r15, %rax
	imulq	%rdi, %rax			// i*n
	leaq	(%rbp,%rax,8), %rsi		// &A[i][0]
	leaq	(%rbx,%rax,8), %rdx		// &B[i][0]

	// Zero accumulators
	vpxor	%ymm4, %ymm4, %ymm4		// A·x accumulator
	vpxor	%ymm5, %ymm5, %ymm5		// B·x accumulator

	// Vector loop, 4 lanes
	movq	%rdi, %rcx
	shrq	$2, %rcx			// n / 4
	xorl	%eax, %eax			// j = 0
	testq	%rcx, %rcx
	je	.Ltail				// n < 4? go scalar directly

.Lvec:
	vmovupd	(%rsi,%rax,8), %ymm6		// A[i][j..j+3]
	vmovupd	(%rdx,%rax,8), %ymm7		// B[i][j..j+3]
	vmovupd	(%r13,%rax,8), %ymm8		// x[j..j+3]
	vmulpd	%ymm8, %ymm6, %ymm6
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$4, %rax
	decq	%rcx
	jne	.Lvec

	// Horizontal reduce ymm4 -> xmm4[0]
	vextractf128 $1, %ymm4, %xmm6
	vaddpd	%xmm6, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4

	// Horizontal reduce ymm5 -> xmm5[0]
	vextractf128 $1, %ymm5, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vhaddpd	%xmm5, %xmm5, %xmm5

	cmpq	%rdi, %rax
	jge	.Ldone				// no tail?

.Ltail:
	// Scalar tail: accumulate in xmm4[0], xmm5[0]
	movsd	(%rsi,%rax,8), %xmm6
	mulsd	(%r13,%rax,8), %xmm6
	addsd	%xmm6, %xmm4
	movsd	(%rdx,%rax,8), %xmm6
	mulsd	(%r13,%rax,8), %xmm6
	addsd	%xmm6, %xmm5
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Ldone:
	// y[i] = alpha * tmp[i] + beta * y[i]
	// Here xmm4=Σ A[i][j]*x[j] (= tmp[i]), xmm5=Σ B[i][j]*x[j] (= y[i])
	mulsd	%xmm2, %xmm4		// alpha * tmp[i]
	mulsd	%xmm3, %xmm5		// beta * y[i]
	addsd	%xmm5, %xmm4		// alpha*tmp + beta*y

	movsd	%xmm4, (%r14,%r15,8)	// y[i]
	movsd	%xmm4, (%r12,%r15,8)	// tmp[i] (scratch, unchecked)

	incq	%r15
	cmpq	%rdi, %r15
	jl	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
