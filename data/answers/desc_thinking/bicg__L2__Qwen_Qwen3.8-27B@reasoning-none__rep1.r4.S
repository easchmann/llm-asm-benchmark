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

	# ---- Compute s = A^T * r ----
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# A is row-major: A[i][j] is at A + i*m + j

	movq	$0, %rax          # j = 0
.Ls_j_loop:
	cmpq	%rbx, %rax
	jge	.Ls_done

	pxor	%xmm0, %xmm0      # accumulator for s[j]

	# Initialize pointer to A[0*m + j] = A + j*8
	movq	%r13, %r11
	shlq	$3, %rax
	addq	%rax, %r11        # r11 = A + j*8

	# Pointer to r[0]
	movq	%r10, %r9
	movq	%r12, %r8         # i counter = n

.Ls_i_loop:
	testq	%r8, %r8
	jle	.Ls_i_done

	# Load A[i*m + j]
	# Current offset from start of column j: i*m*8
	# We need to add m*8 bytes each iteration
	movsd	(%r11), %xmm1
	movsd	(%r9), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	# Advance pointers
	addq	%r11, %r11        # This is wrong, need to add m*8
	# Let me fix: we need to add m*8 to r11 each time
	# Store m*8 somewhere. Let's use r11 differently.

	# Let me redo this section.

.Ls_j_loop:
	cmpq	%rbx, %rax
	jge	.Ls_done

	pxor	%xmm0, %xmm0      # accumulator

	# r11 = pointer to A[j] (start of column j in memory, i.e., A[0*m+j])
	movq	%r13, %r11
	movq	%rax, %rcx
	shlq	$3, %rcx
	addq	%rcx, %r11        # r11 = A + j*8

	# r11_step = m*8 (bytes to advance per row)
	movq	%rbx, %rcx
	shlq	$3, %rcx          # rcx = m*8

	movq	%r10, %r9         # r9 = r pointer
	movq	%r12, %r8         # r8 = n (number of rows)

.Ls_i_loop:
	testq	%r8, %r8
	jle	.Ls_i_done

	movsd	(%r11), %xmm1
	movsd	(%r9), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	%rcx, %r11        # advance A pointer by m*8
	addq	$8, %r9           # advance r pointer
	decq	%r8
	jmp	.Ls_i_loop

.Ls_i_done:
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

	# r11 = pointer to A[i*m] (start of row i)
	movq	%r13, %r11
	movq	%rax, %rcx
	imulq	%rbx, %rcx       # rcx = i*m
	shlq	$3, %rcx
	addq	%rcx, %r11        # r11 = A + i*m*8

	movq	%rbp, %r9         # r9 = p pointer
	movq	%rbx, %r8         # r8 = m (number of columns)

.Lq_j_loop:
	testq	%r8, %r8
	jle	.Lq_j_done

	movsd	(%r11), %xmm1
	movsd	(%r9), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %r11          # advance A pointer
	addq	$8, %r9           # advance p pointer
	decq	%r8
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
