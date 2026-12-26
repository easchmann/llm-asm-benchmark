	.text
	.globl	gesummv
	.type	gesummv, @function

// void gesummv(long n, double alpha, double beta, 
//              const double *A, const double *B, 
//              double *tmp, const double *x, double *y)
//
// Register mapping after prologue:
//   rdi = n
//   xmm0 = alpha
//   xmm1 = beta
//   rsi = A
//   rdx = B
//   rcx = tmp
//   r8  = x
//   r9  = y

gesummv:
	// Prologue
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$8, %rsp           // align stack to 16 bytes

	// Move parameters to callee-saved registers for the outer loops
	movq	%rdi, %r12          // n
	movsd	%xmm0, %xmm8        // alpha
	movsd	%xmm1, %xmm9        // beta
	movq	%rsi, %r13          // A
	movq	%rdx, %r14          // B
	movq	%rcx, %r15          // tmp
	movq	%r8, %rbx           // x
	movq	%r9, %r10           // y

	// First compute tmp = A * x
	xor	%r11, %r11          // i = 0
.Louter_A:
	// Inner loop for row i of A
	xor	%rax, %rax          // j = 0
	xorpd	%xmm10, %xmm10      // sum = 0.0
	movq	%r11, %rcx
	imulq	%r12, %rcx          // i*n
	addq	%r13, %rcx          // &A[i][0]

.Linner_A:
	// sum += A[i][j] * x[j]
	movsd	(%rcx,%rax,8), %xmm0
	mulsd	(%rbx,%rax,8), %xmm0
	addsd	%xmm0, %xmm10
	inc	%rax
	cmpq	%r12, %rax
	jl	.Linner_A

	// tmp[i] = sum
	movsd	%xmm10, (%r15,%r11,8)

	inc	%r11
	cmpq	%r12, %r11
	jl	.Louter_A

	// Now y = alpha * tmp + beta * (B * x)
	// We'll compute y in two passes: first y = beta*(B*x), then add alpha*tmp
	xor	%r11, %r11          // i = 0
.Louter_B:
	xor	%rax, %rax          // j = 0
	xorpd	%xmm10, %xmm10      // sum = 0.0
	movq	%r11, %rcx
	imulq	%r12, %rcx          // i*n
	addq	%r14, %rcx          // &B[i][0]

.Linner_B:
	movsd	(%rcx,%rax,8), %xmm0
	mulsd	(%rbx,%rax,8), %xmm0
	addsd	%xmm0, %xmm10
	inc	%rax
	cmpq	%r12, %rax
	jl	.Linner_B

	// scale sum by beta
	mulsd	%xmm9, %xmm10
	movsd	%xmm10, (%r10,%r11,8)

	inc	%r11
	cmpq	%r12, %r11
	jl	.Louter_B

	// Add alpha * tmp[i] to y[i]
	xor	%r11, %r11
.Ladd_alpha:
	movsd	(%r10,%r11,8), %xmm0
	movsd	(%r15,%r11,8), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r10,%r11,8)
	inc	%r11
	cmpq	%r12, %r11
	jl	.Ladd_alpha

	// Epilogue
	addq	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gesummv, .-gesummv
