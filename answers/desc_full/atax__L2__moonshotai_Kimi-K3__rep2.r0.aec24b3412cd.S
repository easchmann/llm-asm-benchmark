	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# tmp = A * x        (tmp[i] = dot(row i of A, x))
# y   = A^T * tmp    (y[j]  = sum_i A[i*n+j] * tmp[i])
#
# Register usage:
#   rbx = pointer to current row of A (callee-saved, pushed/popped)
#   rax = i (row index)
#   r11 = j (column index)
#   r10 = scratch (loop bound j+8 / j+4)

atax:
	push	%rbx
	mov	%rdx, %rbx			# rbx = &A[0]

	/* ---------------- Phase 1: tmp = A * x ---------------- */
	xor	%eax, %eax			# i = 0
.Lp1_row:
	cmp	%rdi, %rax
	jge	.Lp1_done
	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator 0
	vxorpd	%ymm2, %ymm2, %ymm2		# accumulator 1
	xor	%r11d, %r11d			# j = 0

	# 8 doubles per iteration
.Lp1_8:
	lea	8(%r11), %r10
	cmp	%rsi, %r10
	jg	.Lp1_8_done
	vmovupd	(%rbx,%r11,8), %ymm1
	vmulpd	(%rcx,%r11,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	32(%rbx,%r11,8), %ymm1
	vmulpd	32(%rcx,%r11,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	add	$8, %r11
	jmp	.Lp1_8
.Lp1_8_done:

	# one 4-double group if it fits
	lea	4(%r11), %r10
	cmp	%rsi, %r10
	jg	.Lp1_4_done
	vmovupd	(%rbx,%r11,8), %ymm1
	vmulpd	(%rcx,%r11,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r11
.Lp1_4_done:

	# horizontal sum of ymm0+ymm2 into xmm0 (low lane)
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail (0-3 elements)
.Lp1_scalar:
	cmp	%rsi, %r11
	jge	.Lp1_store
	vmovsd	(%rbx,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r11
	jmp	.Lp1_scalar
.Lp1_store:
	vmovsd	%xmm0, (%r9,%rax,8)		# tmp[i] = result
	inc	%rax
	lea	(%rbx,%rsi,8), %rbx		# advance to next row of A
	jmp	.Lp1_row
.Lp1_done:

	/* ---------------- Phase 2: y = A^T * tmp ---------------- */
	# y = 0
	xor	%r11d, %r11d
	vxorpd	%ymm0, %ymm0, %ymm0
.Linit_4:
	lea	4(%r11), %r10
	cmp	%rsi, %r10
	jg	.Linit_4_done
	vmovupd	%ymm0, (%r8,%r11,8)
	add	$4, %r11
	jmp	.Linit_4
.Linit_4_done:
.Linit_scalar:
	cmp	%rsi, %r11
	jge	.Linit_done
	vmovsd	%xmm0, (%r8,%r11,8)
	inc	%r11
	jmp	.Linit_scalar
.Linit_done:

	xor	%eax, %eax			# i = 0
	mov	%rdx, %rbx			# rbx = &A[0]
.Lp2_row:
	cmp	%rdi, %rax
	jge	.Lp2_done
	vbroadcastsd (%r9,%rax,8), %ymm3	# ymm3 = tmp[i] (all lanes)
	xor	%r11d, %r11d			# j = 0

	# 8 doubles per iteration: y[j] += tmp[i] * A[i*n+j]
.Lp2_8:
	lea	8(%r11), %r10
	cmp	%rsi, %r10
	jg	.Lp2_8_done
	vmovupd	(%rbx,%r11,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r8,%r11,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r11,8)
	vmovupd	32(%rbx,%r11,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	32(%r8,%r11,8), %ymm2, %ymm2
	vmovupd	%ymm2, 32(%r8,%r11,8)
	add	$8, %r11
	jmp	.Lp2_8
.Lp2_8_done:

	# one 4-double group if it fits
	lea	4(%r11), %r10
	cmp	%rsi, %r10
	jg	.Lp2_4_done
	vmovupd	(%rbx,%r11,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r8,%r11,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r11,8)
	add	$4, %r11
.Lp2_4_done:

	# scalar tail (0-3 elements); xmm3 holds tmp[i]
.Lp2_scalar:
	cmp	%rsi, %r11
	jge	.Lp2_next
	vmovsd	(%rbx,%r11,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r8,%r11,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r11,8)
	inc	%r11
	jmp	.Lp2_scalar
.Lp2_next:
	inc	%rax
	lea	(%rbx,%rsi,8), %rbx		# advance to next row of A
	jmp	.Lp2_row
.Lp2_done:

	vzeroupper
	pop	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
