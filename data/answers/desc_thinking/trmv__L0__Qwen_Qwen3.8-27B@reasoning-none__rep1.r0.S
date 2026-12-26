	.text
	.globl trmv
	.type trmv, @function
	.p2align 4

trmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# arg: rdi = n, rsi = L, rdx = x, rcx = y
	movq	%rdi, %rbx     # rbx = n
	movq	%rsi, %r12     # r12 = L
	movq	%rdx, %r13     # r13 = x
	movq	%rcx, %r14     # r14 = y

	cmpq	$0, %rbx
	jle	.Lend

	movq	%rbx, %r10
	decq	%r10            # r10 = n-1
	# loop over rows i from 0 to n-1
	movq	$0, %r11        # r11 = i

.Lrow_loop:
	# compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	# base address for row i: L + i*n
	movq	%r11, %r8
	imulq	%rbx, %r8      # r8 = i * n
	leaq	(%r12, %r8), %r9   # r9 = &L[i*n]

	# inner loop: j from 0 to i
	movq	$0, %r15        # j = 0
	movsd	$0.0, %xmm0     # accumulator = 0.0

	# check if i == 0
	cmpq	$0, %r11
	jne	.Linner_start

.Linner_body_zero:
	# L[i*n + 0] * x[0]
	movsd	(%r9), %xmm1
	movsd	(%r13), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, %xmm0
	jmp	.Lstore_row

.Linner_start:
.Linner_body:
	# L[i*n + j] * x[j]
	movsd	(%r9, %r15, 8), %xmm1
	movsd	(%r13, %r15, 8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r15
	cmpq	%r11, %r15
	jle	.Linner_body

.Lstore_row:
	movsd	%xmm0, (%r14, %r11, 8)

	incq	%r11
	cmpq	%rbx, %r11
	jle	.Lrow_loop

.Lend:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%rbp
	ret

	.size trmv, .-trmv
	.ident "GCC: (x86-64) 10.0.0"
	.section .note.GNU-stack,"",@progbits
