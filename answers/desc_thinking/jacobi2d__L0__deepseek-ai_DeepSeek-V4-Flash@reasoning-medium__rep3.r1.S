.text
.globl jacobi2d
.type jacobi2d, @function

.section .rodata
.align 8
.Lconst0_2:
	.double 0.2

.text
/* Function: jacobi2d */
jacobi2d:
	/* Save callee-saved registers and allocate local storage */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
	movq	%rdi, %r12			# tsteps
	movq	%rsi, %r13			# n
	movq	%rdx, %r14			# A
	movq	%rcx, %r15			# B

	/* row_stride = n * 8 */
	movq	%r13, %rbx
	shlq	$3, %rbx

	/* n_minus_2 = n - 2 */
	movq	%r13, %rbp
	subq	$2, %rbp

	/* vector_count = (n-2) / 4, remainder = (n-2) % 4 */
	movq	%rbp, %rax
	movq	%rax, %rcx
	shrq	$2, %rax
	movq	%rax, -8(%rsp)		# vector_count
	andq	$3, %rcx
	movq	%rcx, -16(%rsp)		# remainder

	/* if (tsteps == 0) goto done */
	testq	%r12, %r12
	jz	.L_done

.L_tloop:
	/* ============ Phase 1: B = f(A) ============ */
	/* i loop: i = 1 to n-2 */
	movq	$1, %rdi
.L_p1_i_loop:
		cmpq	%rbp, %rdi			/* i > n-2 ? */
		jg	.L_p1_done

		/* Compute offset = i * row_stride */
		movq	%rdi, %rax
		imulq	%rbx, %rax

		/* Arow  = A + offset */
		leaq	(%r14,%rax), %rdx
		/* Arow_prev = Arow - row_stride */
		movq	%rdx, %rsi
		subq	%rbx, %rsi
		/* Arow_next = Arow + row_stride */
		leaq	(%rdx,%rbx), %r10
		/* Brow = B + offset */
		leaq	(%r15,%rax), %r8

		/* ---- vector part ---- */
		movq	-8(%rsp), %r9		# vector_count
		testq	%r9, %r9
		je	.L_p1_scalar

		/* load 0.2 broadcast into ymm5 once per row */
		vbroadcastsd .Lconst0_2(%rip), %ymm5

.L_p1_vec_loop:
			/* Load left, center, right; sum horizontally */
			vmovupd	(%rdx), %ymm0	# A[i][j-1] ...
			vmovupd	8(%rdx), %ymm1	# A[i][j] ...
			vmovupd	16(%rdx), %ymm2	# A[i][j+1] ...
			vaddpd	%ymm1, %ymm0, %ymm0
			vaddpd	%ymm2, %ymm0, %ymm0

			/* Add top (row-1) and bottom (row+1) */
			vmovupd	8(%rsi), %ymm3
			vmovupd	8(%r10), %ymm4
			vaddpd	%ymm3, %ymm0, %ymm0
			vaddpd	%ymm4, %ymm0, %ymm0

			/* Multiply by 0.2 and store to B */
			vmulpd	%ymm5, %ymm0, %ymm0
			vmovupd	%ymm0, 8(%r8)

			/* advance all row pointers by 32 bytes (4 doubles) */
			addq	$32, %rdx
			addq	$32, %rsi
			addq	$32, %r10
			addq	$32, %r8

			decq	%r9
			jnz	.L_p1_vec_loop

		/* ---- scalar remainder part ---- */
	.L_p1_scalar:
		movq	-16(%rsp), %rcx		# remainder
		testq	%rcx, %rcx
		je	.L_p1_next_i

	.L_p1_scalar_loop:
			movsd	(%rdx), %xmm0	# A[i][j-1]
			movsd	8(%rdx), %xmm1	# A[i][j]
			movsd	16(%rdx), %xmm2	# A[i][j+1]
			addsd	%xmm1, %xmm0
			addsd	%xmm2, %xmm0
			movsd	8(%rsi), %xmm1	# A[i-1][j]
			movsd	8(%r10), %xmm2	# A[i+1][j]
			addsd	%xmm1, %xmm0
			addsd	%xmm2, %xmm0
			mulsd	.Lconst0_2(%rip), %xmm0
			movsd	%xmm0, 8(%r8)

			addq	$8, %rdx
			addq	$8, %rsi
			addq	$8, %r10
			addq	$8, %r8
			loop	.L_p1_scalar_loop

	.L_p1_next_i:
		incq	%rdi
		jmp	.L_p1_i_loop
.L_p1_done:

	/* ============ Phase 2: A = f(B) ============ */
	/* i loop: i = 1 to n-2 */
	movq	$1, %rdi
.L_p2_i_loop:
		cmpq	%rbp, %rdi			/* i > n-2 ? */
		jg	.L_p2_done

		/* offset = i * row_stride */
		movq	%rdi, %rax
		imulq	%rbx, %rax

		/* Brow  = B + offset (input) */
		leaq	(%r15,%rax), %rdx
		/* Brow_prev = Brow - row_stride */
		movq	%rdx, %rsi
		subq	%rbx, %rsi
		/* Brow_next = Brow + row_stride */
		leaq	(%rdx,%rbx), %r10
		/* Arow = A + offset (output) */
		leaq	(%r14,%rax), %r8

		/* ---- vector part ---- */
		movq	-8(%rsp), %r9		# vector_count
		testq	%r9, %r9
		je	.L_p2_scalar

		vbroadcastsd .Lconst0_2(%rip), %ymm5

.L_p2_vec_loop:
			vmovupd	(%rdx), %ymm0	# B[i][j-1] ...
			vmovupd	8(%rdx), %ymm1	# B[i][j] ...
			vmovupd	16(%rdx), %ymm2	# B[i][j+1] ...
			vaddpd	%ymm1, %ymm0, %ymm0
			vaddpd	%ymm2, %ymm0, %ymm0

			vmovupd	8(%rsi), %ymm3	# B[i-1][j]
			vmovupd	8(%r10), %ymm4	# B[i+1][j]
			vaddpd	%ymm3, %ymm0, %ymm0
			vaddpd	%ymm4, %ymm0, %ymm0

			vmulpd	%ymm5, %ymm0, %ymm0
			vmovupd	%ymm0, 8(%r8)	# store to A

			addq	$32, %rdx
			addq	$32, %rsi
			addq	$32, %r10
			addq	$32, %r8

			decq	%r9
			jnz	.L_p2_vec_loop

		/* ---- scalar remainder ---- */
	.L_p2_scalar:
		movq	-16(%rsp), %rcx
		testq	%rcx, %rcx
		je	.L_p2_next_i

	.L_p2_scalar_loop:
			movsd	(%rdx), %xmm0	# B[i][j-1]
			movsd	8(%rdx), %xmm1	# B[i][j]
			movsd	16(%rdx), %xmm2	# B[i][j+1]
			addsd	%xmm1, %xmm0
			addsd	%xmm2, %xmm0
			movsd	8(%rsi), %xmm1	# B[i-1][j]
			movsd	8(%r10), %xmm2	# B[i+1][j]
			addsd	%xmm1, %xmm0
			addsd	%xmm2, %xmm0
			mulsd	.Lconst0_2(%rip), %xmm0
			movsd	%xmm0, 8(%r8)	# store to A

			addq	$8, %rdx
			addq	$8, %rsi
			addq	$8, %r10
			addq	$8, %r8
			loop	.L_p2_scalar_loop

	.L_p2_next_i:
		incq	%rdi
		jmp	.L_p2_i_loop
.L_p2_done:

	/* decrement tsteps and loop if not zero */
	decq	%r12
	jnz	.L_tloop

.L_done:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
.size jacobi2d, .-jacobi2d
