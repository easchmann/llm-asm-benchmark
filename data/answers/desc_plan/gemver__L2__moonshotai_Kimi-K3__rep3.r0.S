/* gemver -- x86-64, GNU as, AT&T syntax, System V AMD64 ABI
 *
 *   A = A + u1*v1^T + u2*v2^T      (row-wise rank-2 update, in place)
 *   x = x + beta*A^T*y + z         (row-wise accumulation into x, then + z)
 *   w = w + alpha*A*x              (row-wise dot products)
 *
 * Arguments:
 *   rdi = n        rsi = A        rdx = u1       rcx = v1
 *   r8  = u2       r9  = v2
 *   xmm0 = alpha   xmm1 = beta
 *   stack (entry): [rsp+8]=w  [rsp+16]=x  [rsp+24]=y  [rsp+32]=z
 *
 * Persistent registers after prologue:
 *   rbx = n, rbp = A, r12 = x, r13 = y (walked), r14 = w (walked), r15 = z
 *   r10 = n*8 (row stride in bytes)
 *   rsi = (n & ~3)*8 (byte limit of full 256-bit chunks in a row)
 *   xmm0 = alpha (untouched until phase 3), xmm1 = beta (until phase 2)
 */
	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* ---- persistent setup ---- */
	mov	%rdi, %rbx		# rbx = n
	mov	%rsi, %rbp		# rbp = A
	mov	56(%rsp), %r14		# r14 = w   (return addr + 6 pushed regs)
	mov	64(%rsp), %r12		# r12 = x
	mov	72(%rsp), %r13		# r13 = y
	mov	80(%rsp), %r15		# r15 = z
	mov	%rbx, %r10
	shl	$3, %r10		# r10 = n*8
	mov	%r10, %rsi
	and	$-32, %rsi		# rsi = (n*8) rounded down to multiple of 32

/* ================= phase 1: A += u1*v1^T + u2*v2^T ================= */
	mov	%rbx, %rdi		# row counter
	mov	%rbp, %r11		# row pointer
.Lp1_row:
	vbroadcastsd (%rdx), %ymm2	# ymm2 = u1[i]  (all lanes)
	vbroadcastsd (%r8), %ymm3	# ymm3 = u2[i]  (all lanes)
	add	$8, %rdx
	add	$8, %r8
	xor	%eax, %eax		# rax = column byte offset
	cmp	%rsi, %rax
	jae	.Lp1_tailtest
.Lp1_vec:
	vmovupd	(%rcx,%rax), %ymm4	# v1[j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4	# u1[i]*v1[j]
	vmovupd	(%r9,%rax), %ymm5	# v2[j..j+3]
	vmulpd	%ymm3, %ymm5, %ymm5	# u2[i]*v2[j]
	vmovupd	(%r11,%rax), %ymm6	# A[i][j..j+3]
	vaddpd	%ymm4, %ymm6, %ymm6	# + u1*v1
	vaddpd	%ymm5, %ymm6, %ymm6	# + u2*v2
	vmovupd	%ymm6, (%r11,%rax)
	add	$32, %rax
	cmp	%rsi, %rax
	jb	.Lp1_vec
.Lp1_tailtest:
	cmp	%r10, %rax
	jae	.Lp1_next
.Lp1_tail:
	vmovsd	(%rcx,%rax), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4	# low lane of broadcast = u1[i]
	vmovsd	(%r9,%rax), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vmovsd	(%r11,%rax), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r11,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lp1_tail
.Lp1_next:
	add	%r10, %r11		# next row of A
	dec	%rdi
	jnz	.Lp1_row

/* ============ phase 2a: x += beta*A^T*y  (accumulate per row) ============ */
	mov	%rbx, %rdi
	mov	%rbp, %r11
.Lp2_row:
	vmovsd	(%r13), %xmm2		# y[i]
	add	$8, %r13
	vmulsd	%xmm1, %xmm2, %xmm2	# t = y[i]*beta   (xmm1 preserved)
	vbroadcastsd %xmm2, %ymm3	# ymm3 = t (all lanes)   [AVX2]
	xor	%eax, %eax
	cmp	%rsi, %rax
	jae	.Lp2_tailtest
.Lp2_vec:
	vmovupd	(%r11,%rax), %ymm4	# A[i][j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4	# t*A[i][j]
	vmovupd	(%r12,%rax), %ymm5	# x[j..j+3]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r12,%rax)
	add	$32, %rax
	cmp	%rsi, %rax
	jb	.Lp2_vec
.Lp2_tailtest:
	cmp	%r10, %rax
	jae	.Lp2_next
.Lp2_tail:
	vmovsd	(%r11,%rax), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%r12,%rax), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lp2_tail
.Lp2_next:
	add	%r10, %r11
	dec	%rdi
	jnz	.Lp2_row

/* ==================== phase 2b: x += z ==================== */
	xor	%eax, %eax
	cmp	%rsi, %rax
	jae	.Lpz_tailtest
.Lpz_vec:
	vmovupd	(%r15,%rax), %ymm4
	vmovupd	(%r12,%rax), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r12,%rax)
	add	$32, %rax
	cmp	%rsi, %rax
	jb	.Lpz_vec
.Lpz_tailtest:
	cmp	%r10, %rax
	jae	.Lp3_init
.Lpz_tail:
	vmovsd	(%r15,%rax), %xmm4
	vmovsd	(%r12,%rax), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lpz_tail

/* ==================== phase 3: w += alpha*A*x ==================== */
.Lp3_init:
	mov	%rbx, %rdi
	mov	%rbp, %r11
.Lp3_row:
	vxorpd	%ymm7, %ymm7, %ymm7	# 4 partial sums
	xor	%eax, %eax
	cmp	%rsi, %rax
	jae	.Lp3_hsum
.Lp3_vec:
	vmovupd	(%r11,%rax), %ymm4	# A[i][j..j+3]
	vmulpd	(%r12,%rax), %ymm4, %ymm4	# * x[j..j+3]
	vaddpd	%ymm4, %ymm7, %ymm7
	add	$32, %rax
	cmp	%rsi, %rax
	jb	.Lp3_vec
.Lp3_hsum:
	vextractf128 $1, %ymm7, %xmm5	# fold 256 -> 128
	vaddpd	%xmm5, %xmm7, %xmm7
	vshufpd	$1, %xmm7, %xmm7, %xmm5	# bring high lane down
	vaddsd	%xmm5, %xmm7, %xmm7	# total in low 64 of xmm7
	cmp	%r10, %rax
	jae	.Lp3_store
.Lp3_tail:
	vmovsd	(%r11,%rax), %xmm4
	vmulsd	(%r12,%rax), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm7, %xmm7
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lp3_tail
.Lp3_store:
	vmulsd	%xmm0, %xmm7, %xmm7	# alpha * (row . x)
	vmovsd	(%r14), %xmm6		# w[i]
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r14)
	add	$8, %r14
	add	%r10, %r11
	dec	%rdi
	jnz	.Lp3_row

/* ==================== epilogue ==================== */
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
