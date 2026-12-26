	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# SysV x86-64:
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A
	#   %rcx = s
	#   %r8  = q
	#   %r9  = p
	#   stack [%rsp+8] = r

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save args into callee-saved regs
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %rbx		# rbx = A
	movq	%rcx, %r14		# r14 = s
	movq	%r8,  %r15		# r15 = q
	movq	%r9,  %r11		# r11 = p

	# 7th argument (r) is on the stack
	# After pushing rbp and 5 registers, the 7th arg is at:
	# original_rbp + 16
	# Since rbp = original_rbp - 8 (from push rbp), 
	# original_rbp = rbp + 8
	# So 7th arg is at rbp + 8 + 8 = rbp + 16
	lea		16(%rbp), %r9	# r9 = pointer to 7th arg location
	movq	(%r9), %r9		# r9 = r pointer

	# Zero s[0..m-1]
	# Use a loop to zero each element
	movq	%r12, %rax		# rax = m (count)
	movq	%r14, %rdx		# rdx = s (current pointer)
	movapd	%xmm0, %xmm0	# xmm0 = 0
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

	# i = rax
	# Compute pointer to A[i*m]
	movq	%r12, %rcx		# rcx = m
	imulq	%rax, %rcx		# rcx = i*m
	salq	$3, %rcx		# rcx = i*m*8 (byte offset)
	addq	%rbx, %rcx		# rcx = &A[i*m] (row start)

	# Load r[i]
	movsd	(%r9,%rax,8), %xmm1		# xmm1 = r[i]

	# Initialize accumulator for q[i]
	movapd	%xmm0, %xmm3		# xmm3 = 0.0

	# Inner loop: j = 0 to m-1
	movq	$0, %rdx		# j = 0
.Lcol_loop:
	cmpq	%r12, %rdx
	je	.Lcol_done

	# Load A[i][j] = A[i*m + j]
	movsd	(%rcx,%rdx,8), %xmm4		# xmm4 = A[i][j]

	# q_acc += A[i][j] * p[j]
	movsd	(%r11,%rdx,8), %xmm5		# xmm5 = p[j]
	mulsd	%xmm5, %xmm4			# xmm4 = A[i][j] * p[j]
	addsd	%xmm4, %xmm3			# xmm3 += A[i][j] * p[j]

	# s[j] += r[i] * A[i][j]
	# Need A[i][j] again; reload it
	movsd	(%rcx,%rdx,8), %xmm4		# xmm4 = A[i][j]
	mulsd	%xmm1, %xmm4			# xmm4 = r[i] * A[i][j]
	addsd	(%r14,%rdx,8), %xmm4		# xmm4 = s[j] + r[i]*A[i][j]
	movsd	%xmm4, (%r14,%rdx,8)		# s[j] = xmm4

	incq	%rdx
	jmp	.Lcol_loop

.Lcol_done:
	# Store q[i]
	movsd	%xmm3, (%r15,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Lrow_done:
	# Epilogue
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
