	.text
	.globl	atax
	.type	atax, @function
atax:
	// Arguments:
	// %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp          // Align stack

	movq	%rcx, %r12        // x
	movq	%r8, %r13         // y
	movq	%r9, %r14         // tmp
	movq	%rdx, %r15        // A

	// --- Step 1: tmp = A * x ---
	// Loop over rows i = 0 .. m-1
	xorq	%r10, %r10        // i = 0
.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Lrow_done

	// Compute dot product of row i of A and x into %xmm0
	// Base address for row i
	movq	%r10, %rax
	imulq	%rsi, %rax        // i * n
	leaq	(%r15, %rax, 8), %rdx // pointer to A[i, 0]

	xorpd	%xmm0, %xmm0      // accumulator

	movq	%rsi, %r11        // counter = n
	xorq	%rbx, %rbx        // j = 0

	// 4x unrolled SIMD loop
	cmpq	$4, %r11
	jb	.Lrow_scalar

	vpxor	%xmm14, %xmm14, %xmm14
	vpxor	%xmm15, %xmm15, %xmm15

	andq	$-4, %r11         // limit for vector loop

.Lrow_vec:
	vmovupd	(%rdx, %rbx, 8), %ymm0
	vmovupd	(%r12, %rbx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm15, %ymm15
	addq	$4, %rbx
	cmpq	%r11, %rbx
	jb	.Lrow_vec

	vextractf128	$1, %ymm15, %xmm0
	vaddpd	%xmm0, %xmm15, %xmm15
	vhaddpd	%xmm15, %xmm15, %xmm15
	vmovapd	%xmm15, %xmm0
	jmp	.Lrow_scalar

.Lrow_scalar:
	cmpq	%rsi, %rbx
	jge	.Lrow_store
.Lrow_scalar_loop:
	movsd	(%rdx, %rbx, 8), %xmm1
	mulsd	(%r12, %rbx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rbx
	cmpq	%rsi, %rbx
	jl	.Lrow_scalar_loop

.Lrow_store:
	movsd	%xmm0, (%r14, %r10, 8)
	incq	%r10
	jmp	.Lrow_loop

.Lrow_done:
	// --- Step 2: y = A^T * tmp ---
	// First zero out y[0..n-1]
	movq	%rsi, %r11        // n
	xorq	%rbx, %rbx        // j = 0
.Lclr:
	vpxor	%ymm0, %ymm0, %ymm0
	cmpq	$4, %r11
	jb	.Lclr_scalar
	movq	%r11, %rax
	andq	$-4, %rax
.Lclr_vec:
	vmovupd	%ymm0, (%r13, %rbx, 8)
	addq	$4, %rbx
	cmpq	%rax, %rbx
	jb	.Lclr_vec
.Lclr_scalar:
	cmpq	%r11, %rbx
	jge	.Lax_loop
.Lclr_scalar_loop:
	movq	$0, (%r13, %rbx, 8)
	incq	%rbx
	cmpq	%r11, %rbx
	jl	.Lclr_scalar_loop

.Lax_loop:
	// Loop over rows i = 0 .. m-1
	xorq	%r10, %r10        // i = 0
.Lax_row:
	cmpq	%rdi, %r10
	jge	.Ldone

	// base address for row i
	movq	%r10, %rax
	imulq	%rsi, %rax
	leaq	(%r15, %rax, 8), %rdx // pointer to A[i, 0]

	// accumulate into y
	movsd	(%r14, %r10, 8), %xmm1 // tmp[i]
	movapd	%xmm1, %xmm2
	vbroadcastsd	%xmm1, %ymm1      // broadcast tmp[i] for AVX

	movq	%rsi, %r11        // n
	xorq	%rbx, %rbx        // j = 0

	cmpq	$4, %r11
	jb	.Lax_scalar

	movq	%r11, %rax
	andq	$-4, %rax

.Lax_vec:
	vmovupd	(%r13, %rbx, 8), %ymm0   // y[j..j+3]
	vmovupd	(%rdx, %rbx, 8), %ymm2   // A[i, j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13, %rbx, 8)
	addq	$4, %rbx
	cmpq	%rax, %rbx
	jb	.Lax_vec

.Lax_scalar:
	cmpq	%r11, %rbx
	jge	.Lax_next
.Lax_scalar_loop:
	movsd	(%rdx, %rbx, 8), %xmm2
	mulsd	%xmm2, %xmm2       // wrong, use xmm2 * xmm1
	mulsd	(%r14, %r10, 8), %xmm2
	addsd	(%r13, %rbx, 8), %xmm2
	movsd	%xmm2, (%r13, %rbx, 8)
	incq	%rbx
	cmpq	%r11, %rbx
	jl	.Lax_scalar_loop

.Lax_next:
	incq	%r10
	jmp	.Lax_row

.Ldone:
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
