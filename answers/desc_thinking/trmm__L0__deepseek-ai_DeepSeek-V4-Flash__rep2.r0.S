	.text
	.globl trmm
	.type trmm, @function

// void trmm(long m, long n, double alpha, const double *A, double *B)
// rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp	// align stack

	mov	%rdi, %r15	// m
	mov	%rsi, %r14	// n
	mov	%rdx, %r13	// A
	mov	%rcx, %r12	// B
	movsd	%xmm0, (%rsp)	// store alpha

	// outer loop i = 0 .. m-1
	xor	%ebx, %ebx	// i = 0
.Louter:
	cmp	%r15, %rbx
	jge	.Ldone

	// inner loop j = 0 .. n-1
	xor	%ecx, %ecx	// j = 0
.Linner:
	cmp	%r14, %rcx
	jge	.Lnext_i

	// compute index = i*n + j
	mov	%rbx, %rax
	imul	%r14, %rax
	add	%rcx, %rax
	lea	(%r12,%rax,8), %r10	// &B[i*n + j]

	// start with B[i*n + j] (value it currently holds)
	movsd	(%r10), %xmm1

	// k = i+1 .. m-1
	mov	%rbx, %r11
	add	$1, %r11	// k = i+1
	cmp	%r15, %r11
	jge	.Lscale		// if k >= m, skip

.Lkloop:
	// A[k*m + i]
	mov	%r11, %rax
	imul	%r15, %rax
	add	%rbx, %rax	// index in A
	leaq	(%r13,%rax,8), %r8
	movsd	(%r8), %xmm2

	// B[k*n + j]
	mov	%r11, %rax
	imul	%r14, %rax
	add	%rcx, %rax
	leaq	(%r12,%rax,8), %r9
	movsd	(%r9), %xmm3

	// B[i*n + j] += A[k*m+i] * B[k*n+j]
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	inc	%r11
	cmp	%r15, %r11
	jl	.Lkloop

.Lscale:
	// B[i*n + j] = alpha * B[i*n + j]
	mulsd	(%rsp), %xmm1
	movsd	%xmm1, (%r10)

	inc	%ecx		// j++
	jmp	.Linner

.Lnext_i:
	inc	%ebx		// i++
	jmp	.Louter

.Ldone:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size trmm, .-trmm
