# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes B := alpha * A^T * B, where A is unit lower triangular.
# Output row i of B is alpha * (B(i,:) + sum_{k>i} A(k,i) * B(k,:)).
# Output row i depends only on input rows i..m-1, so processing rows
# top-down (i = 0 .. m-1) in place is correct.

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14

	# ---- setup of loop invariants ----
	mov	%rsi, %rbx
	shl	$3, %rbx			# rbx = 8*n   (B row byte stride / row length)
	mov	%rdi, %r12
	shl	$3, %r12			# r12 = 8*m   (A row byte stride)
	mov	%rdi, %rax
	imul	%rbx, %rax			# rax = 8*m*n
	mov	%rcx, %rbp
	add	%rax, %rbp			# rbp = B + 8*m*n (end of B, k-loop bound)
	mov	%rsi, %rax
	and	$-4, %rax
	shl	$3, %rax
	mov	%rax, %r13			# r13 = 8*(n & -4) (vector byte limit)

	# broadcast alpha into all 4 lanes of ymm0 (low lane serves scalar use)
	vunpcklpd	%xmm0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	xor	%r8d, %r8d			# r8 = i = 0
	mov	%rcx, %r9			# r9 = &B(0,0) (current B row base)
	lea	(%rdx,%r12), %r14		# r14 = &A(1,0) => &A(i+1,i)
	jmp	.Ltest_i

# ---------------- outer loop over rows i ----------------
	.p2align	4
.Lloop_i:
	# ---- vector loop: columns in groups of 4 (32 bytes) ----
	xor	%eax, %eax			# rax = j byte offset = 0
	jmp	.Ltest_vec
.Lloop_vec:
	vmovupd	(%r9,%rax), %ymm1		# acc = B(i, j..j+3)
	lea	(%r9,%rbx), %r10		# r10 = &B(i+1, 0) => &B(k,0)
	mov	%r14, %r11			# r11 = &A(i+1, i) => &A(k,i)
	jmp	.Ltest_kvec
.Lloop_kvec:
	vmovupd	(%r10,%rax), %ymm2		# B(k, j..j+3)
	vbroadcastsd	(%r11), %ymm3		# A(k,i)
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1		# acc += A(k,i) * B(k,j..j+3)
	add	%rbx, %r10			# next k row of B
	add	%r12, %r11			# next k row of A (same column i)
.Ltest_kvec:
	cmp	%rbp, %r10
	jb	.Lloop_kvec
	vmulpd	%ymm0, %ymm1, %ymm1		# acc *= alpha
	vmovupd	%ymm1, (%r9,%rax)		# store B(i, j..j+3)
	add	$32, %rax
.Ltest_vec:
	cmp	%r13, %rax
	jb	.Lloop_vec

	# ---- scalar tail: remaining n & 3 columns ----
	# rax = r13 on entry here (0 if the vector loop never ran)
	jmp	.Ltest_scalar
.Lloop_scalar:
	vmovsd	(%r9,%rax), %xmm1		# acc = B(i,j)
	lea	(%r9,%rbx), %r10		# r10 = &B(i+1, 0)
	mov	%r14, %r11			# r11 = &A(i+1, i)
	jmp	.Ltest_kscalar
.Lloop_kscalar:
	vmovsd	(%r10,%rax), %xmm2		# B(k,j)
	vmovsd	(%r11), %xmm3			# A(k,i)
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1		# acc += A(k,i) * B(k,j)
	add	%rbx, %r10
	add	%r12, %r11
.Ltest_kscalar:
	cmp	%rbp, %r10
	jb	.Lloop_kscalar
	vmulsd	%xmm0, %xmm1, %xmm1		# acc *= alpha
	vmovsd	%xmm1, (%r9,%rax)		# store B(i,j)
	add	$8, %rax
.Ltest_scalar:
	cmp	%rbx, %rax
	jb	.Lloop_scalar

	# advance to next output row
	add	%rbx, %r9			# r9 = &B(i+1, 0)
	lea	8(%r14,%r12), %r14		# r14 = &A(i+2, i+1); 8*(m+1) bytes
	inc	%r8
.Ltest_i:
	cmp	%rdi, %r8
	jb	.Lloop_i

	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
