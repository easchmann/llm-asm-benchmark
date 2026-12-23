	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V AMD64 calling convention:
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = s
	#   r8  = q
	#   r9  = p
	#   [rsp] = r (7th argument, on stack)

	# Save registers we will use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp
	push	%r10
	push	%r11

	# Save arguments
	movq	%rdi, %rbx        # m
	movq	%rsi, %r12        # n
	movq	%rdx, %r13        # A
	movq	%rcx, %r14        # s
	movq	%r8, %r15         # q
	movq	%r9, %rbp         # p
	# After 8 pushes, the original [rsp] is now at [rsp+64]
	movq	64(%rsp), %r10    # r

	# Precompute m*8 for A pointer stride
	# m is in rbx, m*8 bytes
	movq	%rbx, %r11
	shlq	$3, %r11          # r11 = m*8 (stride for A columns)

	# ---- Compute s = A^T * r ----
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# A is row-major: A[i][j] is at A + i*m + j

	movq	$0, %rax          # j = 0
.Ls_j_loop:
	cmpq	%rbx, %rax
	jge	.Ls_done

	pxor	%xmm0, %xmm0      # accumulator for s[j]

	# Initialize pointer to A[0*m + j] = A + j*8
	movq	%r13, %r9
	shlq	$3, %rax
	addq	%rax, %r9         # r9 = A + j*8

	# Pointer to r[0]
	movq	%r10, %r8         # r8 = r pointer
	movq	%r12, %rcx       # rcx = n (number of rows)

.Ls_i_loop:
	testq	%rcx, %rcx
	jle	.Ls_i_done

	# Load A[i*m + j] and r[i]
	movsd	(%r9), %xmm1
	movsd	(%r8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	# Advance pointers
	addq	%r11, %r9         # advance A pointer by m*8
	addq	$8, %r8           # advance r pointer
	decq	%rcx
	jmp	.Ls_i_loop

.Ls_i_done:
	# Save j back to rax for indexing s
	# rax currently still holds j
	movsd	%xmm0, (%r14, %rax, 8)   # s[j] = accumulator
	incq	%rax
	jmp	.Ls_j_loop

.Ls_done:
	# ---- Compute q = A * p ----
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# A is row-major: A[i][j] is at A + i*m + j

	movq	$0, %rax          # i = 0
.Lq_i_loop:
	cmpq	%r12, %rax
	jge	.Lq_done

	pxor	%xmm0, %xmm0      # accumulator for q[i]

	# r9 = pointer to A[i*m] (start of row i)
	movq	%r13, %r9
	movq	%rax, %rcx
	imulq	%rbx, %rcx       # rcx = i*m
	shlq	$3, %rcx
	addq	%rcx, %r9         # r9 = A + i*m*8

	movq	%rbp, %r8         # r8 = p pointer
	movq	%rbx, %rcx       # rcx = m (number of columns)

.Lq_j_loop:
	testq	%rcx, %rcx
	jle	.Lq_j_done

	movsd	(%r9), %xmm1
	movsd	(%r8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %r9           # advance A pointer
	addq	$8, %r8           # advance p pointer
	decq	%rcx
	jmp	.Lq_j_loop

.Lq_j_done:
	movsd	%xmm0, (%r15, %rax, 8)   # q[i] = accumulator
	incq	%rax
	jmp	.Lq_i_loop

.Lq_done:
	# Restore registers
	pop	%r11
	pop	%r10
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	bicg, .-bicg
