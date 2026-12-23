	.section .rodata
	.align 8
.Lthree:
	.double 3.0

	.text
	.globl jacobi1d
	.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#   Uses only caller-saved registers: rax, rdi, r9, xmm0.

jacobi1d:
	testq	%rdi, %rdi
	jle	.Ldone

	leaq	-1(%rsi), %r9		# r9 = n-1 (exclusive upper bound for i)

.Lstep:
	# Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2
	movq	$1, %rax
.Lp1:
	cmpq	%r9, %rax
	jge	.Lp1_done
	movsd	-8(%rdx,%rax,8), %xmm0	# A[i-1]
	addsd	(%rdx,%rax,8), %xmm0	# + A[i]
	addsd	8(%rdx,%rax,8), %xmm0	# + A[i+1]
	divsd	.Lthree(%rip), %xmm0
	movsd	%xmm0, (%rcx,%rax,8)	# B[i]
	incq	%rax
	jmp	.Lp1
.Lp1_done:

	# Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2
	movq	$1, %rax
.Lp2:
	cmpq	%r9, %rax
	jge	.Lp2_done
	movsd	-8(%rcx,%rax,8), %xmm0	# B[i-1]
	addsd	(%rcx,%rax,8), %xmm0	# + B[i]
	addsd	8(%rcx,%rax,8), %xmm0	# + B[i+1]
	divsd	.Lthree(%rip), %xmm0
	movsd	%xmm0, (%rdx,%rax,8)	# A[i]
	incq	%rax
	jmp	.Lp2
.Lp2_done:

	decq	%rdi
	jnz	.Lstep

.Ldone:
	ret

	.size	jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
