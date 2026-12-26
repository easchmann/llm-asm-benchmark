	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes B <- alpha * A^T * B, where A is unit lower triangular
# (only entries A[k,i] with k > i are read; the diagonal is implicitly 1):
#
#   B[i,j] <- alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
#
# Output rows are processed from i = 0 upward, which is safe in place:
# row i reads only rows i+1..m-1, which have not been overwritten yet.

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rdi,8), %r12		# r12 = A row stride in bytes = 8*m
	leaq	(,%rsi,8), %r13		# r13 = B row stride in bytes = 8*n
	movq	%rdi, %rbx		# rbx = rows remaining = m - i
	leaq	(%rdx,%r12), %r14	# r14 = &A[i+1,i], initially &A[1,0]
	movq	%rcx, %r15		# r15 = &B[i,0], initially &B[0,0]

	# Broadcast alpha into all four lanes of ymm0.
	# Low lane of xmm0 keeps alpha for the scalar path.
	vmovddup	%xmm0, %xmm0
	vperm2f128	$0x00, %ymm0, %ymm0, %ymm0

# ------------------------ loop over output rows ------------------------
.Lrow:
	movq	%rsi, %r8		# r8 = columns remaining in this row
	xorl	%eax, %eax		# rax = column byte offset

# -------- blocks of 16 columns (four 4-double accumulators) --------
	cmpq	$16, %r8
	jb	.Lcols4_entry
.Lblk16:
	vmovupd	(%r15,%rax), %ymm2
	vmovupd	32(%r15,%rax), %ymm3
	vmovupd	64(%r15,%rax), %ymm4
	vmovupd	96(%r15,%rax), %ymm5

	leaq	-1(%rbx), %r9		# r9 = number of source rows k
	testq	%r9, %r9
	jz	.Lblk16_store
	movq	%r14, %r10		# r10 = &A[k,i], starts k = i+1
	leaq	(%r15,%r13), %r11	# r11 = &B[k,j], starts k = i+1
	addq	%rax, %r11
.Lk16:
	vbroadcastsd	(%r10), %ymm1	# A[k,i] in all lanes
	vmovupd	(%r11), %ymm6
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	32(%r11), %ymm6
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmovupd	64(%r11), %ymm6
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	96(%r11), %ymm6
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	addq	%r12, %r10		# next k row of A
	addq	%r13, %r11		# next k row of B
	decq	%r9
	jnz	.Lk16
.Lblk16_store:
	vmulpd	%ymm0, %ymm2, %ymm2	# scale by alpha
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vmulpd	%ymm0, %ymm5, %ymm5
	vmovupd	%ymm2, (%r15,%rax)
	vmovupd	%ymm3, 32(%r15,%rax)
	vmovupd	%ymm4, 64(%r15,%rax)
	vmovupd	%ymm5, 96(%r15,%rax)
	addq	$128, %rax
	subq	$16, %r8
	cmpq	$16, %r8
	jae	.Lblk16

# -------- blocks of 4 columns (one 4-double accumulator) --------
.Lcols4_entry:
	cmpq	$4, %r8
	jb	.Lscalar_entry
.Lblk4:
	vmovupd	(%r15,%rax), %ymm2

	leaq	-1(%rbx), %r9
	testq	%r9, %r9
	jz	.Lblk4_store
	movq	%r14, %r10
	leaq	(%r15,%r13), %r11
	addq	%rax, %r11
.Lk4:
	vbroadcastsd	(%r10), %ymm1
	vmovupd	(%r11), %ymm6
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	%r12, %r10
	addq	%r13, %r11
	decq	%r9
	jnz	.Lk4
.Lblk4_store:
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax)
	addq	$32, %rax
	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lblk4

# -------- remaining 0..3 scalar columns --------
.Lscalar_entry:
	testq	%r8, %r8
	jz	.Lnext_row
.Lblk1:
	vmovsd	(%r15,%rax), %xmm2	# accumulator = old B[i,j]

	leaq	-1(%rbx), %r9
	testq	%r9, %r9
	jz	.Lblk1_store
	movq	%r14, %r10
	leaq	(%r15,%r13), %r11
	addq	%rax, %r11
.Lk1:
	vmovsd	(%r10), %xmm1		# A[k,i]
	vmovsd	(%r11), %xmm6		# B[k,j]
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	addq	%r12, %r10
	addq	%r13, %r11
	decq	%r9
	jnz	.Lk1
.Lblk1_store:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha is in low lane of xmm0
	vmovsd	%xmm2, (%r15,%rax)
	addq	$8, %rax
	decq	%r8
	jnz	.Lblk1

# ------------------------ advance to next row ------------------------
.Lnext_row:
	addq	%r13, %r15		# next output row of B
	leaq	8(%r14,%r12), %r14	# &A[i+1,i] -> &A[i+2,i+1]
	decq	%rbx
	jnz	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
