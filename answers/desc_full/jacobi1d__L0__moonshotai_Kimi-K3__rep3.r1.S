/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (long t = 0; t < tsteps; t++) {
 *     for (long i = 1; i < n - 1; i++)
 *         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
 *     for (long i = 1; i < n - 1; i++)
 *         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
 * }
 *
 * Uses 256-bit AVX vectors for the bulk of each pass and scalar code
 * for the remaining tail elements.  Only elements 1 .. n-2 are
 * written; elements 0 and n-1 keep their boundary values.
 *
 * Note: xmm3 is the low 128 bits of ymm3, so the single 256-bit load
 * of the constant 3.0 serves both the vdivpd and the vdivsd paths.
 */
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	test	%rdi, %rdi
	jle	.Ldone			# nothing to do if tsteps <= 0

	mov	%rsi, %r8
	sub	$2, %r8
	and	$-4, %r8
	add	$1, %r8			# r8  = 1 + ((n-2) & ~3): end of vector part
	lea	-1(%rsi), %r11		# r11 = n - 1: end of interior range
	vmovupd	.LC3v(%rip), %ymm3	# ymm3 = [3.0,3.0,3.0,3.0]; xmm3 = 3.0
	xor	%r9d, %r9d		# r9  = t = 0

.Ltime_loop:
	/* ---- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---- */
	mov	$1, %eax		# i = 1
	cmp	%r8, %rax
	jge	.Lb_scalar_test
.Lb_vector:
	vmovupd	-8(%rdx,%rax,8), %ymm0		# A[i-1 .. i+2]
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0	# + A[i .. i+3]
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0	# + A[i+1 .. i+4]
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)		# B[i .. i+3]
	add	$4, %rax
	cmp	%r8, %rax
	jl	.Lb_vector
.Lb_scalar_test:
	cmp	%r11, %rax
	jge	.Lpass_a
.Lb_scalar:
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	add	$1, %rax
	cmp	%r11, %rax
	jl	.Lb_scalar

.Lpass_a:
	/* ---- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---- */
	mov	$1, %eax		# i = 1
	cmp	%r8, %rax
	jge	.La_scalar_test
.La_vector:
	vmovupd	-8(%rcx,%rax,8), %ymm0		# B[i-1 .. i+2]
	vaddpd	(%rcx,%rax,8), %ymm0, %ymm0	# + B[i .. i+3]
	vaddpd	8(%rcx,%rax,8), %ymm0, %ymm0	# + B[i+1 .. i+4]
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)		# A[i .. i+3]
	add	$4, %rax
	cmp	%r8, %rax
	jl	.La_vector
.La_scalar_test:
	cmp	%r11, %rax
	jge	.Lnext_step
.La_scalar:
	vmovsd	-8(%rcx,%rax,8), %xmm0
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rcx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	add	$1, %rax
	cmp	%r11, %rax
	jl	.La_scalar

.Lnext_step:
	add	$1, %r9
	cmp	%rdi, %r9
	jl	.Ltime_loop

.Ldone:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.align	32
.LC3v:
	.double	3.0
	.double	3.0
	.double	3.0
	.double	3.0

	.section .note.GNU-stack,"",@progbits
