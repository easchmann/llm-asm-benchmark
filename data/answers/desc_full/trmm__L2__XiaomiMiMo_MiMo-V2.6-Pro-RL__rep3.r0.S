/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *      B := alpha * A^T * B
 *
 * A : m x m, row-major, unit lower triangular
 *     (diagonal is implicitly 1, only the strictly lower part A[k][i], k>i,
 *      is meaningful; the rest of A is ignored)
 * B : m x n, row-major, read and overwritten in place.
 *
 * Element-wise
 *      C[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 * The output rows are produced from the top down (i = 0,1,...).  Before row
 * i is written, the rows i..m-1 of B still contain their original values, so
 * the update in place is safe.
 *
 * Implementation: column stripes of B are processed inside-out; every stripe
 * is swept over all rows of B and uses a column of A (strided by 8*m).
 *   32 columns : 8 ymm accumulators + hardware prefetching   (hot loop)
 *    8 columns : 2 ymm accumulators
 *    4 columns : 1 ymm accumulator
 *    2 columns : 1 xmm accumulator (2 doubles)
 *    1 column  : scalar (vmovsd / vfmadd231sd)
 * Software pipelining of FMA chains is unnecessary for the wide path: its
 * iteration time (loads + FMAs) already exceeds the FMA latency.
 *
 * Registers
 *   rdi = m, rsi = n                     (constants)
 *   rdx = A, rcx = B                     (constants)
 *   r9  = 8*n   row stride of B
 *   r10 = 8*m   row stride of A
 *   r15 = &B[0][n]  (one past the end of a row of B)
 *   r8  = &B[0][j]  (first column of the current stripe)
 *   rbx = &B[i][j]
 *   r11 = &A[i+1][i]  (A column base, advanced by 8*(m+1) per i)
 *   r12 = rows left (m-i)
 *   r13 = k count    (m-i-1)
 *   rax = &A[k][i] , rbp = &B[k][j]      (loop pointers)
 *   ymm14 = alpha broadcast
 *
 * System V AMD64 ABI, GNU assembler (AT&T), x86-64 Linux.
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
	testq	%rdi, %rdi
	jz	.Lret

	vbroadcastsd	%xmm0, %ymm14		# alpha in all lanes
	leaq	(,%rsi,8), %r9		# r9  = 8*n  (row stride of B)
	leaq	(,%rdi,8), %r10		# r10 = 8*m  (row stride of A)
	leaq	(%rcx,%rsi,8), %r15	# r15 = end of a row of B
	movq	%rcx, %r8		# r8  = current stripe start

# =====================================================================
#  32 columns per stripe : 8 x 4 doubles
# =====================================================================
	.p2align 4
.Lw32:
	movq	%r15, %rax
	subq	%r8, %rax
	cmpq	$256, %rax		# 32 doubles = 256 bytes
	jb	.Lw8

	movq	%rdi, %r12		# rows left = m
	movq	%r8, %rbx		# rbx = &B[i][j]
	leaq	(%rdx,%r10), %r11	# r11 = &A[1][0]  (i = 0)
	.p2align 4
.Li32:
	leaq	-1(%r12), %r13		# k count = m-i-1
	vmovupd	0(%rbx), %ymm0
	vmovupd	32(%rbx), %ymm1
	vmovupd	64(%rbx), %ymm2
	vmovupd	96(%rbx), %ymm3
	vmovupd	128(%rbx), %ymm4
	vmovupd	160(%rbx), %ymm5
	vmovupd	192(%rbx), %ymm6
	vmovupd	224(%rbx), %ymm7
	movq	%r11, %rax		# aptr = &A[i+1][i]
	leaq	(%rbx,%r9), %rbp	# bptr = &B[i+1][j]
	testq	%r13, %r13
	jz	.Ls32

	.p2align 4
.Lk32:
	vbroadcastsd	(%rax), %ymm8
	vfmadd231pd	0(%rbp), %ymm8, %ymm0
	vfmadd231pd	32(%rbp), %ymm8, %ymm1
	vfmadd231pd	64(%rbp), %ymm8, %ymm2
	vfmadd231pd	96(%rbp), %ymm8, %ymm3
	vfmadd231pd	128(%rbp), %ymm8, %ymm4
	vfmadd231pd	160(%rbp), %ymm8, %ymm5
	vfmadd231pd	192(%rbp), %ymm8, %ymm6
	vfmadd231pd	224(%rbp), %ymm8, %ymm7
	addq	%r10, %rax
	addq	%r9, %rbp
	prefetcht0	(%rax,%r10,4)	# A[k+5][i]
	prefetcht0	(%rbp,%r9,4)	# first line of B[k+5][j..]
	decq	%r13
	jnz	.Lk32

.Ls32:
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm3, %ymm3
	vmulpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm14, %ymm5, %ymm5
	vmulpd	%ymm14, %ymm6, %ymm6
	vmulpd	%ymm14, %ymm7, %ymm7
	vmovupd	%ymm0, 0(%rbx)
	vmovupd	%ymm1, 32(%rbx)
	vmovupd	%ymm2, 64(%rbx)
	vmovupd	%ymm3, 96(%rbx)
	vmovupd	%ymm4, 128(%rbx)
	vmovupd	%ymm5, 160(%rbx)
	vmovupd	%ymm6, 192(%rbx)
	vmovupd	%ymm7, 224(%rbx)
	addq	%r9, %rbx		# next row of B
	leaq	8(%r11,%r10), %r11	# next A column element base
	decq	%r12
	jnz	.Li32
	addq	$256, %r8
	jmp	.Lw32

# =====================================================================
#  8 columns per stripe : 2 x 4 doubles
# =====================================================================
	.p2align 4
.Lw8:
	movq	%r15, %rax
	subq	%r8, %rax
	cmpq	$64, %rax		# 8 doubles = 64 bytes
	jb	.Lw4

	movq	%rdi, %r12
	movq	%r8, %rbx
	leaq	(%rdx,%r10), %r11
	.p2align 4
.Li8:
	leaq	-1(%r12), %r13
	vmovupd	0(%rbx), %ymm0
	vmovupd	32(%rbx), %ymm1
	movq	%r11, %rax
	leaq	(%rbx,%r9), %rbp
	testq	%r13, %r13
	jz	.Ls8
.Lk8:
	vbroadcastsd	(%rax), %ymm8
	vfmadd231pd	0(%rbp), %ymm8, %ymm0
	vfmadd231pd	32(%rbp), %ymm8, %ymm1
	addq	%r10, %rax
	addq	%r9, %rbp
	decq	%r13
	jnz	.Lk8
.Ls8:
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vmovupd	%ymm0, 0(%rbx)
	vmovupd	%ymm1, 32(%rbx)
	addq	%r9, %rbx
	leaq	8(%r11,%r10), %r11
	decq	%r12
	jnz	.Li8
	addq	$64, %r8
	jmp	.Lw8

# =====================================================================
#  4 columns per stripe : 1 x 4 doubles
# =====================================================================
	.p2align 4
.Lw4:
	movq	%r15, %rax
	subq	%r8, %rax
	cmpq	$32, %rax		# 4 doubles = 32 bytes
	jb	.Lw2

	movq	%rdi, %r12
	movq	%r8, %rbx
	leaq	(%rdx,%r10), %r11
	.p2align 4
.Li4:
	leaq	-1(%r12), %r13
	vmovupd	0(%rbx), %ymm0
	movq	%r11, %rax
	leaq	(%rbx,%r9), %rbp
	testq	%r13, %r13
	jz	.Ls4
.Lk4:
	vbroadcastsd	(%rax), %ymm8
	vfmadd231pd	0(%rbp), %ymm8, %ymm0
	addq	%r10, %rax
	addq	%r9, %rbp
	decq	%r13
	jnz	.Lk4
.Ls4:
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%rbx)
	addq	%r9, %rbx
	leaq	8(%r11,%r10), %r11
	decq	%r12
	jnz	.Li4
	addq	$32, %r8
	jmp	.Lw4

# =====================================================================
#  2 columns per stripe : 1 x 2 doubles (xmm)
# =====================================================================
	.p2align 4
.Lw2:
	movq	%r15, %rax
	subq	%r8, %rax
	cmpq	$16, %rax		# 2 doubles = 16 bytes
	jb	.Lw1

	movq	%rdi, %r12
	movq	%r8, %rbx
	leaq	(%rdx,%r10), %r11
	.p2align 4
.Li2:
	leaq	-1(%r12), %r13
	vmovupd	0(%rbx), %xmm0
	movq	%r11, %rax
	leaq	(%rbx,%r9), %rbp
	testq	%r13, %r13
	jz	.Ls2
.Lk2:
	vbroadcastsd	(%rax), %xmm8
	vfmadd231pd	0(%rbp), %xmm8, %xmm0
	addq	%r10, %rax
	addq	%r9, %rbp
	decq	%r13
	jnz	.Lk2
.Ls2:
	vmulpd	%xmm14, %xmm0, %xmm0
	vmovupd	%xmm0, 0(%rbx)
	addq	%r9, %rbx
	leaq	8(%r11,%r10), %r11
	decq	%r12
	jnz	.Li2
	addq	$16, %r8
	jmp	.Lw2

# =====================================================================
#  1 column : scalar
# =====================================================================
	.p2align 4
.Lw1:
	movq	%r15, %rax
	subq	%r8, %rax
	testq	%rax, %rax
	jz	.Lret

	movq	%rdi, %r12
	movq	%r8, %rbx
	leaq	(%rdx,%r10), %r11
	.p2align 4
.Li1:
	leaq	-1(%r12), %r13
	vmovsd	0(%rbx), %xmm0
	movq	%r11, %rax
	leaq	(%rbx,%r9), %rbp
	testq	%r13, %r13
	jz	.Ls1
.Lk1:
	vmovsd	(%rax), %xmm8
	vfmadd231sd	0(%rbp), %xmm8, %xmm0
	addq	%r10, %rax
	addq	%r9, %rbp
	decq	%r13
	jnz	.Lk1
.Ls1:
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%rbx)
	addq	%r9, %rbx
	leaq	8(%r11,%r10), %r11
	decq	%r12
	jnz	.Li1

# =====================================================================
.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
