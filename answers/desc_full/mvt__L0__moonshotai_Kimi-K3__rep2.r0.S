/* mvt.S
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Uses AVX (256-bit vectors = 4 doubles). No AVX-512, no calls.
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	push	%rbx
	push	%r12
	push	%r13

	lea	(,%rdi,8), %r13		# r13 = 8*n = A row stride (bytes)
	mov	%rdi, %rbx
	and	$-16, %rbx		# rbx = n & ~15 (16-wide loop limit)
	mov	%rdi, %r12
	and	$-4, %r12		# r12 = n & ~3  (4-wide loop limit)

	#==========================================================
	# Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]   (row dot product)
	#==========================================================
	xor	%r10d, %r10d		# i = 0
	mov	%r9, %r11		# r11 -> current row of A
.Lp1_for_i:
	cmp	%rdi, %r10
	jge	.Lp1_end
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial-sum accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xor	%eax, %eax		# j = 0

.Lp1_j16:				# 16 elements / iteration
	cmp	%rbx, %rax
	jge	.Lp1_j4
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	32(%r11,%rax,8), %ymm5
	vmovupd	64(%r11,%rax,8), %ymm6
	vmovupd	96(%r11,%rax,8), %ymm7
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rcx,%rax,8), %ymm5, %ymm5
	vmulpd	64(%rcx,%rax,8), %ymm6, %ymm6
	vmulpd	96(%rcx,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	add	$16, %rax
	jmp	.Lp1_j16

.Lp1_j4:				# 4 elements / iteration
	cmp	%r12, %rax
	jge	.Lp1_hsum
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	add	$4, %rax
	jmp	.Lp1_j4

.Lp1_hsum:				# reduce accumulators to a scalar
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 = running total

.Lp1_js:				# scalar remainder of the row
	cmp	%rdi, %rax
	jge	.Lp1_store
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	(%rcx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	inc	%rax
	jmp	.Lp1_js

.Lp1_store:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)	# x1[i] += dot product
	add	%r13, %r11		# advance to next row of A
	inc	%r10
	jmp	.Lp1_for_i
.Lp1_end:

	#==========================================================
	# Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]   (column dot product)
	# Vectorize over i in blocks of 4 with j as the inner loop, so
	# every element of A is read exactly once and each lane
	# accumulates in ascending j order.
	#==========================================================
	mov	%rdi, %rbx
	and	$-2, %rbx		# rbx = n & ~1 (pair loop limit)
	xor	%r10d, %r10d		# i = 0
.Lp2_for_i:
	cmp	%r12, %r10
	jge	.Lp2_tail_i
	vmovupd	(%rdx,%r10,8), %ymm0	# acc0 = x2[i..i+3]
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1 = 0
	mov	%r9, %r11		# r11 -> row j of A
	xor	%eax, %eax		# j = 0
.Lp2_j2:				# two j's per iteration
	cmp	%rbx, %rax
	jge	.Lp2_j1
	vbroadcastsd	(%r8,%rax,8), %ymm2
	vmovupd	(%r11,%r10,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	add	%r13, %r11		# row j+1
	vbroadcastsd	8(%r8,%rax,8), %ymm2
	vmovupd	(%r11,%r10,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	add	%r13, %r11		# row j+2
	add	$2, %rax
	jmp	.Lp2_j2
.Lp2_j1:				# leftover j when n is odd
	cmp	%rdi, %rax
	jge	.Lp2_istore
	vbroadcastsd	(%r8,%rax,8), %ymm2
	vmovupd	(%r11,%r10,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
.Lp2_istore:
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r10,8)	# store x2[i..i+3]
	add	$4, %r10
	jmp	.Lp2_for_i

.Lp2_tail_i:				# remaining n & 3 columns, scalar
	cmp	%rdi, %r10
	jge	.Lall_done
	vmovsd	(%rdx,%r10,8), %xmm0
	lea	(%r9,%r10,8), %r11	# r11 -> A[0*n + i]
	xor	%eax, %eax		# j = 0
.Lp2_tail_j:
	cmp	%rdi, %rax
	jge	.Lp2_tail_store
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	%r13, %r11		# next row, same column
	inc	%rax
	jmp	.Lp2_tail_j
.Lp2_tail_store:
	vmovsd	%xmm0, (%rdx,%r10,8)
	inc	%r10
	jmp	.Lp2_tail_i

.Lall_done:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
