	.text
	.globl mm3
	.type mm3, @function
	.p2align 4

mm3:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	subq	$16, %rsp
	andq	$-32, %rsp

	movq	%rdi, 8(%rsp)      # ni
	movq	%rsi, 16(%rsp)     # nj
	movq	%rdx, 24(%rsp)     # nk
	movq	%rcx, 32(%rsp)     # nl
	movq	%r8,  40(%rsp)     # nm
	movq	%r9,  48(%rsp)     # E
	movq	8(%rsp+16),  56(%rsp)   # A
	movq	16(%rsp+16), 64(%rsp)   # B
	movq	24(%rsp+16), 72(%rsp)   # F
	movq	32(%rsp+16), 80(%rsp)   # C
	movq	40(%rsp+16), 88(%rsp)   # D
	movq	48(%rsp+16), 96(%rsp)   # G

	movq	8(%rsp),  %rbx     # ni
	movq	16(%rsp), %rsi     # nj
	movq	24(%rsp), %rdx     # nk
	movq	32(%rsp), %rcx     # nl
	movq	40(%rsp), %r8      # nm
	movq	48(%rsp), %r9      # E
	movq	56(%rsp), %r12     # A
	movq	64(%rsp), %r13     # B
	movq	72(%rsp), %r14     # F
	movq	80(%rsp), %r15     # C
	movq	88(%rsp), %rbp     # D
	movq	96(%rsp), %rax     # G

	# ===== GEMM1: E = A * B =====
	movq	$0, %r10
	jmp	.Lg1it
.Lg1i:
	movq	$0, %r11
	jmp	.Lg1jt
.Lg1j:
	movq	%r10, %rdi
	imulq	%rsi, %rdi
	addq	%r11, %rdi
	movd	%eax, %xmm0
	movd	%eax, %xmm1
	pxor	%xmm0, %xmm0
	movq	$0, %r12
	jmp	.Lg1kt
.Lg1k:
	movq	%r10, %rdi
	imulq	%rdx, %rdi
	addq	%r12, %rdi
	movsd	0(%r12,%rdi,8), %xmm1
	movq	%r12, %rdi
	imulq	%rsi, %rdi
	addq	%r11, %rdi
	movsd	0(%r13,%rdi,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r12
.Lg1kt:
	cmpq	%rdx, %r12
	jl	.Lg1k
	movsd	%xmm0, 0(%r9,%rdi,8)
	addq	$1, %r11
.Lg1jt:
	cmpq	%rsi, %r11
	jl	.Lg1j
	addq	$1, %r10
.Lg1it:
	cmpq	%rbx, %r10
	jl	.Lg1i

	# ===== GEMM2: F = C * D =====
	movq	$0, %r10
	jmp	.Lg2it
.Lg2i:
	movq	$0, %r11
	jmp	.Lg2jt
.Lg2j:
	movq	%r10, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movd	%eax, %xmm0
	movd	%eax, %xmm1
	pxor	%xmm0, %xmm0
	movq	$0, %r12
	jmp	.Lg2kt
.Lg2k:
	movq	%r10, %rdi
	imulq	%r8, %rdi
	addq	%r12, %rdi
	movsd	0(%r15,%rdi,8), %xmm1
	movq	%r12, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movsd	0(%rbp,%rdi,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r12
.Lg2kt:
	cmpq	%r8, %r12
	jl	.Lg2k
	movsd	%xmm0, 0(%r14,%rdi,8)
	addq	$1, %r11
.Lg2jt:
	cmpq	%rcx, %r11
	jl	.Lg2j
	addq	$1, %r10
.Lg2it:
	cmpq	%rsi, %r10
	jl	.Lg2i

	# ===== GEMM3: G = E * F =====
	movq	$0, %r10
	jmp	.Lg3it
.Lg3i:
	movq	$0, %r11
	jmp	.Lg3jt
.Lg3j:
	movq	%r10, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movd	%eax, %xmm0
	movd	%eax, %xmm1
	pxor	%xmm0, %xmm0
	movq	$0, %r12
	jmp	.Lg3kt
.Lg3k:
	movq	%r10, %rdi
	imulq	%rsi, %rdi
	addq	%r12, %rdi
	movsd	0(%r9,%rdi,8), %xmm1
	movq	%r12, %rdi
	imulq	%rcx, %rdi
	addq	%r11, %rdi
	movsd	0(%r14,%rdi,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	addq	$1, %r12
.Lg3kt:
	cmpq	%rsi, %r12
	jl	.Lg3k
	movsd	%xmm0, 0(%rax,%rdi,8)
	addq	$1, %r11
.Lg3jt:
	cmpq	%rcx, %r11
	jl	.Lg3j
	addq	$1, %r10
.Lg3it:
	cmpq	%rbx, %r10
	jl	.Lg3i

	addq	$16, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mm3, .-mm3
