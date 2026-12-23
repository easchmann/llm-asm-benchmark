	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# SysV x86-64 calling convention:
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A
	#   %rcx = s
	#   %r8  = q
	#   %r9  = p
	#   7th arg (r) is on the stack

	# Prologue: align stack to 16 bytes and save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# The 7th argument (r) was at the original RSP + 8 (after return address)
	# Original RSP = RBP + 8
	# So r is at [RBP + 8 + 8] = [RBP + 16]
	movq	16(%rbp), %r11		# r11 = r pointer

	# Save arguments into callee-saved registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %rbx		# rbx = A
	movq	%rcx, %r14		# r14 = s
	movq	%r8,  %r15		# r15 = q
	# r9 = p (already in r9)

	# Zero s[0..m-1]
	movq	%r12, %rax		# count = m
	movq	%r14, %rdx		# ptr = s
	pxor	%xmm0, %xmm0		# xmm0 = 0.0
.Lzero_loop:
	cmpq	$0, %rax
	jle	.Lzero_done
	movapd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	jmp	.Lzero_loop
.Lzero_done:

	# Main loop: for i = 0 to n-1
	movq	$0, %rax		# i = 0
.Lrow_loop:
	cmpq	%r13, %rax
	je	.Lrow_done

	# Compute pointer to A[i*m]
	movq	%r12, %rcx		# rcx = m
	imulq	%rax, %rcx		# rcx = i * m
	salq	$3, %rcx		# rcx = i * m * 8 (byte offset)
	addq	%rbx, %rcx		# rcx = &A[i*m] (row start)

	# Load r[i] into xmm1
	movsd	(%r11,%rax,8), %xmm1	# xmm1 = r[i]

	# Initialize accumulator for q[i] to 0.0
	pxor	%xmm3, %xmm3		# xmm3 = 0.0

	# Inner loop: j = 0 to m-1
	movq	$0, %rdx		# j = 0
.Lcol_loop:
	cmpq	%r12, %rdx
	je	.Lcol_done

	# Load A[i][j]
	movsd	(%rcx,%rdx,8), %xmm4		# xmm4 = A[i][j]

	# Load p[j]
	movsd	(%r9,%rdx,8), %xmm5		# xmm5 = p[j]

	# Compute A[i][j] * p[j]
	mulsd	%xmm5, %xmm4			# xmm4 = A[i][j] * p[j]

	# Accumulate into q_acc
	addsd	%xmm4, %xmm3			# xmm3 += A[i][j] * p[j]

	# We still need A[i][j] for the s update, but xmm4 was overwritten.
	# Reload A[i][j]
	movsd	(%rcx,%rdx,8), %xmm4		# xmm4 = A[i][j]

	# Compute r[i] * A[i][j]
	mulsd	%xmm1, %xmm4			# xmm4 = r[i] * A[i][j]

	# Update s[j] += r[i] * A[i][j]
	movsd	(%r14,%rdx,8), %xmm6		# xmm6 = s[j]
	addsd	%xmm4, %xmm6			# xmm6 = s[j] + r[i]*A[i][j]
	movsd	%xmm6, (%r14,%rdx,8)		# s[j] = xmm6

	incq	%rdx
	jmp	.Lcol_loop

.Lcol_done:
	# Store q[i]
	movsd	%xmm3, (%r15,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Lrow_done:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
