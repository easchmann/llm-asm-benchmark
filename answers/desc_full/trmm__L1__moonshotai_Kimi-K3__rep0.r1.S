# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# System V AMD64: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Rows are processed in increasing i, so B[k] (k > i) still holds its
# original values when row i is computed.
#
# NOTE: xmm0 (alpha) gets clobbered by the vector accumulator, so alpha
# is parked in xmm15/ymm15 at entry and only those are used afterwards.

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# ymm15 = alpha in all four lanes; xmm15 low lane = alpha (scalar use)
	vmovddup %xmm0, %xmm1
	vinsertf128 $1, %xmm1, %ymm1, %ymm15

	lea	(,%rsi,8), %r9		# r9  = 8*n  (row stride of B in bytes)
	lea	(,%rdi,8), %r11		# r11 = 8*m  (row stride of A in bytes)
	mov	%rsi, %rbp
	and	$-4, %rbp		# rbp = n rounded down to a multiple of 4

	xor	%r8d, %r8d		# r8  = i = 0
	mov	%rcx, %r10		# r10 = &B[i][0]
	lea	(%rdx,%r11), %r15	# r15 = &A[i+1][i]   (i=0 -> &A[1][0])

.Lrow:
	cmp	%rdi, %r8
	jge	.Lret

	xor	%ebx, %ebx		# rbx = j = 0

# ---------- vector part: 4 columns per iteration ----------
.Lvec:
	cmp	%rbp, %rbx
	jae	.Lscalar
	vmovupd (%r10,%rbx,8), %ymm0	# acc = B[i][j..j+3]
	mov	%r15, %r12		# r12 = &A[k][i],   k = i+1
	lea	(%r10,%r9), %r13	# r13 = &B[k][0],   k = i+1
	mov	%rdi, %r14
	sub	%r8, %r14
	dec	%r14			# r14 = number of k terms = m-1-i
	test	%r14, %r14
	jz	.Lvstore
.Lvk:
	vmovupd (%r13,%rbx,8), %ymm2	# B[k][j..j+3]
	vbroadcastsd (%r12), %ymm3	# A[k][i] in all lanes
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# acc += A[k][i] * B[k][j..j+3]
	add	%r11, %r12		# next k: A row stride
	add	%r9, %r13		# next k: B row stride
	dec	%r14
	jnz	.Lvk
.Lvstore:
	vmulpd	%ymm15, %ymm0, %ymm0	# acc *= alpha
	vmovupd %ymm0, (%r10,%rbx,8)
	add	$4, %rbx
	jmp	.Lvec

# ---------- scalar part: leftover columns (n % 4) ----------
.Lscalar:
	cmp	%rsi, %rbx
	jae	.Lnextrow
	vmovsd	(%r10,%rbx,8), %xmm4	# acc = B[i][j]
	mov	%r15, %r12
	lea	(%r10,%r9), %r13
	mov	%rdi, %r14
	sub	%r8, %r14
	dec	%r14			# r14 = m-1-i
	test	%r14, %r14
	jz	.Lsstore
.Lsk:
	vmovsd	(%r13,%rbx,8), %xmm5	# B[k][j]
	vmulsd	(%r12), %xmm5, %xmm5	# * A[k][i]
	vaddsd	%xmm5, %xmm4, %xmm4
	add	%r11, %r12
	add	%r9, %r13
	dec	%r14
	jnz	.Lsk
.Lsstore:
	vmulsd	%xmm15, %xmm4, %xmm4	# acc *= alpha (xmm15, not clobbered xmm0)
	vmovsd	%xmm4, (%r10,%rbx,8)
	inc	%rbx
	jmp	.Lscalar

.Lnextrow:
	add	%r9, %r10		# &B[i+1][0]
	lea	8(%r15,%r11), %r15	# &A[i+2][i+1] = &A[i+1][i] + (m+1)*8
	inc	%r8
	jmp	.Lrow

.Lret:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
