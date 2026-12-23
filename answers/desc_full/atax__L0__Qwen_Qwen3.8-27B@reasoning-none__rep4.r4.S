	.text
	.globl	atax
	.type	atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	.cfi_startproc
	pushq	%rbp
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %rbp, -8
	movq	%rsp, %rbp
	.cfi_def_cfa_offset 16

	pushq	%rbx
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %rbx, -8
	pushq	%r12
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r12, -8
	pushq	%r13
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r13, -8
	pushq	%r14
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r14, -8
	pushq	%r15
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r15, -8
	pushq	%r11
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r11, -8

	# Save arguments in callee-saved or non-clobbered registers
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8, %rbx		# y
	movq	%r9, %r11		# tmp

	# Zero out y[0..n-1]
	movq	$0, %rcx
.Lzero_y_loop:
	cmpq	%r13, %rcx
	jge	.Lzero_y_end
	movsd	$.LC0, %xmm0
	movsd	%xmm0, (%rbx,%rcx,8)
	incl	%rcx
	jmp	.Lzero_y_loop
.Lzero_y_end:

	# Main loop: for i = 0 to m-1
	movq	$0, %rax		# i in rax
.Louter_loop:
	cmpq	%r12, %rax
	jge	.Ldone

	# Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	movsd	$.LC0, %xmm0		# accumulator
	movq	$0, %rcx		# j = 0

	# Precompute base offset for A row i: r14 + rax*r13*8
	movq	%rax, %rdx
	imulq	%r13, %rdx
	shlq	$3, %rdx
	addq	%r14, %rdx		# &A[i*n]

.Ldot_loop:
	cmpq	%r13, %rcx
	jge	.Ldot_done

	movsd	(%rdx,%rcx,8), %xmm1		# A[i*n+j]
	movsd	(%r15,%rcx,8), %xmm2		# x[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incl	%rcx
	jmp	.Ldot_loop
.Ldot_done:

	# Store tmp[i]
	movsd	%xmm0, (%r11,%rax,8)

	# Update y[j] += A[i*n+j] * tmp[i] for j = 0..n-1
	movq	$0, %rcx
.Lupdate_y_loop:
	cmpq	%r13, %rcx
	jge	.Lupdate_y_done

	movsd	(%rdx,%rcx,8), %xmm1		# A[i*n+j]
	mulsd	%xmm0, %xmm1			# * tmp[i]
	addsd	(%rbx,%rcx,8), %xmm1		# + y[j]
	movsd	%xmm1, (%rbx,%rcx,8)		# y[j] = result

	incl	%rcx
	jmp	.Lupdate_y_loop
.Lupdate_y_done:

	incl	%rax
	jmp	.Louter_loop
.Ldone:

	# Epilogue
	.cfi_adjust_cfa_offset -8
	popq	%r11
	.cfi_restore %r11
	.cfi_adjust_cfa_offset -8
	popq	%r15
	.cfi_restore %r15
	.cfi_adjust_cfa_offset -8
	popq	%r14
	.cfi_restore %r14
	.cfi_adjust_cfa_offset -8
	popq	%r13
	.cfi_restore %r13
	.cfi_adjust_cfa_offset -8
	popq	%r12
	.cfi_restore %r12
	.cfi_adjust_cfa_offset -8
	popq	%rbx
	.cfi_restore %rbx
	.cfi_adjust_cfa_offset -8
	popq	%rbp
	.cfi_restore %rbp
	ret
	.cfi_endproc

	.size	atax, .-atax
	.section .rodata
.LC0:
	.value	0, 0x0
	.section .note.GNU-stack, "", @progbits
