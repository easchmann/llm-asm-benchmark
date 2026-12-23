# jacobi2d: 5-point stencil, two half-steps per time step (A->B, then B->A).
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64, GNU assembler, AT&T syntax. Uses AVX (no AVX-512).

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14

	mov	%rdi, %r14		# r14 = tsteps counter
	mov	%rsi, %r13		# r13 = n (row length in doubles)
	test	%r14, %r14
	jz	.Ldone

	# m = n - 2 (interior rows == interior columns per row)
	lea	-2(%r13), %rax
	mov	%rax, %rbp
	shr	$2, %rbp		# rbp = q = m >> 2 (full 4-double vectors)
	and	$3, %rax
	mov	%rax, %rsi		# rsi = r = m & 3 (scalar remainder)

	# ymm15 = 0.2 broadcast to all four lanes
	vbroadcastsd	.Lc02(%rip), %ymm15

	# rbx = source base (A initially), r12 = destination base (B initially)
	mov	%rdx, %rbx
	mov	%rcx, %r12

.Ltime:
	# Each time step runs the same pass body twice; an xchg between
	# passes swaps source/destination, and a second xchg after pass 2
	# restores the roles for the next time step.
	mov	$2, %eax

.Lpass:
	# Rebuild pointers for this pass from the current bases:
	# r11 = &src(1,1)   = src + 8n + 8
	# r8  = &src(0,1)   = src + 8        (upper neighbor row)
	# r9  = &src(2,1)   = src + 16n + 8  (lower neighbor row)
	# r10 = &dst(1,1)   = dst + 8n + 8
	lea	(%rbx,%r13,8), %r11
	addq	$8, %r11
	leaq	8(%rbx), %r8
	leaq	(%rbx,%r13,8), %r9
	leaq	(%r9,%r13,8), %r9
	addq	$8, %r9
	lea	(%r12,%r13,8), %r10
	addq	$8, %r10

	lea	-2(%r13), %rdi		# rdi = m inner rows (rows 1 .. n-2)

.Lrow:
	# Vector loop: 4 interior columns per iteration (only if q > 0)
	test	%rbp, %rbp
	jz	.Lscalar
	mov	%rbp, %rcx
.Lvec:
	vmovupd	(%r8), %ymm0		# A[i-1][j .. j+3]
	vmovupd	(%r9), %ymm1		# A[i+1][j .. j+3]
	vmovupd	(%r11), %ymm2		# A[i][j .. j+3]      (center)
	vmovupd	-8(%r11), %ymm3		# A[i][j-1 .. j+2]   (left)
	vmovupd	8(%r11), %ymm4		# A[i][j+1 .. j+4]   (right)
	vaddpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10)
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	addq	$32, %r11
	dec	%rcx
	jnz	.Lvec

.Lscalar:
	# Scalar remainder loop: r interior columns (only if r > 0)
	test	%rsi, %rsi
	jz	.Lrowend
	mov	%rsi, %rdx
.Lsclr:
	vmovsd	(%r8), %xmm0
	vmovsd	(%r9), %xmm1
	vmovsd	(%r11), %xmm2
	vmovsd	-8(%r11), %xmm3
	vmovsd	8(%r11), %xmm4
	vaddsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10)
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	dec	%rdx
	jnz	.Lsclr

.Lrowend:
	# Net advance per row: 8m + 16 = 8n bytes => same column offset next row
	addq	$16, %r8
	addq	$16, %r9
	addq	$16, %r10
	addq	$16, %r11
	dec	%rdi
	jnz	.Lrow

	# Swap roles: source <-> destination for the second half-step
	xchg	%rbx, %r12
	dec	%eax
	jnz	.Lpass

	dec	%r14
	jnz	.Ltime

.Ldone:
	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.section .rodata
	.align	8
.Lc02:
	.double	0.2
