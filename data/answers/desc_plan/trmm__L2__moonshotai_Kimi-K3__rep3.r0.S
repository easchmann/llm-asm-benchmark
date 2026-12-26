# trmm: B = alpha * A^T * B,  A unit lower triangular (m x m), B (m x n), row-major.
#
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Elementwise:  out[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
# Sweeping i in increasing order is safe in place: row i only reads rows >= i,
# which are still original when row i is computed.
#
# Register map:
#   rbx  = 8*m                    (A row stride, byte stride of the k-scan over A)
#   rbp  = 8*n                    (B row stride / row length in bytes)
#   r12  = i                      (current output row)
#   r13  = &B[i][0]
#   r14  = &A[(i+1)*m + i]        (first used element of column i; advances by rbx+8)
#   r15  = &A[m*m + i]            (one-past-end of the column-i scan; advances by 8)
#   rax  = A scan pointer in the k-loop
#   r8   = j byte offset within the row
#   r9   = B scan pointer in the k-loop
#   r10  = column-block bound (reused per block width)
#   ymm8 = alpha broadcast to 4 lanes (xmm8 low half used by the xmm/scalar tails)
#   ymm9 = broadcast of current A[k][i]
#   ymm4-ymm7 accumulators, ymm0-ymm3 product temporaries.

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

	vbroadcastsd	%xmm0, %ymm8		# ymm8 = alpha x4

	movq	%rdi, %rbx
	shlq	$3, %rbx			# rbx = 8*m
	movq	%rsi, %rbp
	shlq	$3, %rbp			# rbp = 8*n
	movq	%rbx, %rax
	imulq	%rdi, %rax			# rax = 8*m*m
	leaq	(%rdx,%rax), %r15		# r15 = A + 8*m*m (+ 8*i per row)
	leaq	(%rdx,%rbx), %r14		# r14 = &A[1][0]
	movq	%rcx, %r13			# r13 = &B[0][0]
	xorl	%r12d, %r12d			# i = 0

.Lrow_loop:
	cmpq	%rdi, %r12
	jge	.Ldone				# while (i < m)

	xorl	%r8d, %r8d			# j byte offset = 0

# ---------------- 16-double blocks (128 bytes) ----------------
	leaq	-128(%rbp), %r10
.L16_loop:
	cmpq	%r10, %r8
	jg	.L16_done			# signed: while r8 <= 8n-128
	vmovupd	(%r13,%r8), %ymm4
	vmovupd	32(%r13,%r8), %ymm5
	vmovupd	64(%r13,%r8), %ymm6
	vmovupd	96(%r13,%r8), %ymm7
	movq	%r14, %rax			# A scan: &A[(i+1)*m + i]
	leaq	(%r13,%rbp), %r9
	addq	%r8, %r9			# B scan: &B[i+1][j]
	cmpq	%r15, %rax
	jae	.L16_kdone
.L16_kbody:
	vbroadcastsd	(%rax), %ymm9		# A[k][i]
	vmulpd	(%r9), %ymm9, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmulpd	32(%r9), %ymm9, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmulpd	64(%r9), %ymm9, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	96(%r9), %ymm9, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	addq	%rbx, %rax
	addq	%rbp, %r9
	cmpq	%r15, %rax
	jb	.L16_kbody
.L16_kdone:
	vmulpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%r8)
	vmulpd	%ymm8, %ymm5, %ymm5
	vmovupd	%ymm5, 32(%r13,%r8)
	vmulpd	%ymm8, %ymm6, %ymm6
	vmovupd	%ymm6, 64(%r13,%r8)
	vmulpd	%ymm8, %ymm7, %ymm7
	vmovupd	%ymm7, 96(%r13,%r8)
	addq	$128, %r8
	jmp	.L16_loop
.L16_done:

# ---------------- 4-double blocks (32 bytes) ----------------
	leaq	-32(%rbp), %r10
.L4_loop:
	cmpq	%r10, %r8
	jg	.L4_done			# signed: while r8 <= 8n-32
	vmovupd	(%r13,%r8), %ymm4
	movq	%r14, %rax
	leaq	(%r13,%rbp), %r9
	addq	%r8, %r9
	cmpq	%r15, %rax
	jae	.L4_kdone
.L4_kbody:
	vbroadcastsd	(%rax), %ymm9
	vmulpd	(%r9), %ymm9, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	%rbx, %rax
	addq	%rbp, %r9
	cmpq	%r15, %rax
	jb	.L4_kbody
.L4_kdone:
	vmulpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%r8)
	addq	$32, %r8
	jmp	.L4_loop
.L4_done:

# ---------------- 2-double block (16 bytes, at most once) ----------------
	leaq	-16(%rbp), %r10
.L2_loop:
	cmpq	%r10, %r8
	jg	.L2_done			# signed: while r8 <= 8n-16
	vmovupd	(%r13,%r8), %xmm4
	movq	%r14, %rax
	leaq	(%r13,%rbp), %r9
	addq	%r8, %r9
	cmpq	%r15, %rax
	jae	.L2_kdone
.L2_kbody:
	vmovsd	(%rax), %xmm9
	vbroadcastsd	%xmm9, %xmm9		# both lanes = A[k][i]
	vmulpd	(%r9), %xmm9, %xmm0
	vaddpd	%xmm0, %xmm4, %xmm4
	addq	%rbx, %rax
	addq	%rbp, %r9
	cmpq	%r15, %rax
	jb	.L2_kbody
.L2_kdone:
	vmulpd	%xmm8, %xmm4, %xmm4
	vmovupd	%xmm4, (%r13,%r8)
	addq	$16, %r8
	jmp	.L2_loop
.L2_done:

# ---------------- scalar tail (at most once per row) ----------------
.L1_loop:
	cmpq	%rbp, %r8
	jge	.L1_done			# while r8 < 8n
	vmovsd	(%r13,%r8), %xmm4
	movq	%r14, %rax
	leaq	(%r13,%rbp), %r9
	addq	%r8, %r9
	cmpq	%r15, %rax
	jae	.L1_kdone
.L1_kbody:
	vmovsd	(%rax), %xmm9			# A[k][i]
	vmulsd	(%r9), %xmm9, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	addq	%rbx, %rax
	addq	%rbp, %r9
	cmpq	%r15, %rax
	jb	.L1_kbody
.L1_kdone:
	vmulsd	%xmm8, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%r8)
	addq	$8, %r8
	jmp	.L1_loop
.L1_done:

	# advance to next row
	addq	%rbp, %r13			# &B[i+1][0]
	leaq	8(%r14,%rbx), %r14		# &(i+2,i+1) element of next column
	addq	$8, %r15			# end pointer follows column index
	incq	%r12
	jmp	.Lrow_loop

.Ldone:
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
