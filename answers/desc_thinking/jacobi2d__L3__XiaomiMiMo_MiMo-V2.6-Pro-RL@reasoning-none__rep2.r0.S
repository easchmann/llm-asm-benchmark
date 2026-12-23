	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# System V ABI:
#   rdi = tsteps (long) - number of time steps
#   rsi = n (long)      - matrix dimension
#   rdx = A (double*)   - first matrix (row-major n x n)
#   rcx = B (double*)   - second matrix (row-major n x n)
jacobi2d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Keep stack 16-byte aligned: 5 pushes after movq %rsp, %rbp means
	# we are at rbp-40; push one more to reach rbp-48 (16-byte aligned
	# if entry rsp % 16 == 8, which is required by the calling convention).

	# Register assignment:
	#   rdi = tsteps
	#   rsi = n
	#   rdx = current source matrix pointer (scalar loop uses this)
	#   rcx = dest matrix pointer
	#   r12 = n
	#   r13 = n*8 (row stride in bytes)
	#   r14 = n-2  (number of columns iterated per row)
	#   r15 = interior row count = n-2
	#   r8  = loop counters...
	# After computing derived values, we restructure so that within each
	# of the two half-steps we have:
	#   rdi = src
	#   rsi = dst
	#   rcx = n

	movq	%rsi, %r12            # r12 = n
	leaq	(%rsi,%rsi), %rax     # rax = 2n
	# compute n-2 in r14
	leaq	-2(%rsi), %r14        # r14 = n-2
	leaq	-2(%rsi), %r15        # r15 = n-2  (rows)
	movq	%r12, %rax
	salq	$3, %rax              # rax = n*8
	movq	%rax, %r13            # r13 = row stride in bytes

	# Save A, B, n, tsteps across the loops.
	pushq	%rdx                  # [rbp-56] = A
	pushq	%rcx                  # [rbp-64] = B
	pushq	%rdi                  # [rbp-72] = tsteps
	pushq	%rsi                  # [rbp-80] = n

	movsd	.Lfifth(%rip), %xmm15 # 0.2

	# ----------------------------------------------------------------
	# outer loop: for each tstep
	# ----------------------------------------------------------------
.Ltime_loop:
	movq	-72(%rbp), %r8        # tsteps
	testq	%r8, %r8
	jz	.Ldone
	decq	%r8
	movq	%r8, -72(%rbp)

	# ------------------------------------------------------------
	# half-step 1: A -> B
	#   src = A (rdi), dst = B (rsi)
	# ------------------------------------------------------------
	movq	-56(%rbp), %rdi       # A
	movq	-64(%rbp), %rsi       # B
	movq	-80(%rbp), %rcx       # n

	movq	$1, %r8               # i = 1
.Lrow_loop1:
	cmpq	%r15, %r8
	jae	.Lrow_done1

	# row offsets
	movq	%r8, %rax
	imulq	%rcx, %rax            # rax = i*n
	leaq	(%rdi,%rax,8), %r9    # r9 = &A[i][0]
	leaq	(%rsi,%rax,8), %r10   # r10 = &B[i][0]

	# pointers to neighbouring rows of A
	subq	%rcx, %rax            # rax = (i-1)n
	leaq	(%rdi,%rax,8), %r11   # r11 = &A[i-1][0]
	addq	%rcx, %rax
	addq	%rcx, %rax            # rax = (i+1)n  (recompute from (i-1)n + 2n)
	# careful: rax currently = (i-1)n; add 2n:
	# done above.  rax now = (i+1)n
	leaq	(%rdi,%rax,8), %r12   # r12 = &A[i+1][0]

	movq	$1, %rax              # j = 1
.Lcol_loop1:
	cmpq	%r14, %rax
	jae	.Lcol_done1

	# Compute 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
	movsd	(%r9,%rax,8), %xmm0     # A[i][j]
	addsd	-8(%r9,%rax,8), %xmm0   # + A[i][j-1]
	addsd	8(%r9,%rax,8), %xmm0    # + A[i][j+1]
	addsd	(%r11,%rax,8), %xmm0    # + A[i-1][j]
	addsd	(%r12,%rax,8), %xmm0    # + A[i+1][j]
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r10,%rax,8)    # B[i][j]

	incq	%rax
	jmp	.Lcol_loop1

.Lcol_done1:
	incq	%r8
	jmp	.Lrow_loop1

.Lrow_done1:

	# ------------------------------------------------------------
	# half-step 2: B -> A
	#   src = B (rdi), dst = A (rsi)
	# ------------------------------------------------------------
	movq	-64(%rbp), %rdi       # B
	movq	-56(%rbp), %rsi       # A
	movq	-80(%rbp), %rcx       # n

	movq	$1, %r8               # i = 1
.Lrow_loop2:
	cmpq	%r15, %r8
	jae	.Lrow_done2

	movq	%r8, %rax
	imulq	%rcx, %rax            # rax = i*n
	leaq	(%rdi,%rax,8), %r9    # r9 = &B[i][0]
	leaq	(%rsi,%rax,8), %r10   # r10 = &A[i][0]

	subq	%rcx, %rax
	leaq	(%rdi,%rax,8), %r11   # r11 = &B[i-1][0]
	addq	%rcx, %rax
	addq	%rcx, %rax            # rax = (i+1)n
	leaq	(%rdi,%rax,8), %r12   # r12 = &B[i+1][0]

	movq	$1, %rax              # j = 1
.Lcol_loop2:
	cmpq	%r14, %rax
	jae	.Lcol_done2

	movsd	(%r9,%rax,8), %xmm0
	addsd	-8(%r9,%rax,8), %xmm0
	addsd	8(%r9,%rax,8), %xmm0
	addsd	(%r11,%rax,8), %xmm0
	addsd	(%r12,%rax,8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r10,%rax,8)

	incq	%rax
	jmp	.Lcol_loop2

.Lcol_done2:
	incq	%r8
	jmp	.Lrow_loop2

.Lrow_done2:
	jmp	.Ltime_loop

.Ldone:
	popq	%rsi
	popq	%rdi
	popq	%rcx
	popq	%rdx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
.Lfifth:
	.double	0.2
