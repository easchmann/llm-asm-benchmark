# ---------------------------------------------------------------------------
# spmv -- CSR sparse matrix - dense vector product
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64:
#   nrows  = rdi
#   ncols  = rsi        (not needed by the algorithm)
#   rowptr = rdx
#   col    = rcx
#   val    = r8
#   x      = r9
#   y      = 8(%rsp)   (first stack argument, above the return address)
#
# Iterated row-wise; the inner dot product is scalar SSE2 (mulsd/addsd),
# unrolled by two with independent accumulators.  Only SSE2 is used, which
# is part of the guaranteed x86-64 baseline, so no CPU-feature fault can
# occur regardless of what the host supports (this was the previous
# failure mode: a SIGILL from AVX2-only instructions on a host that does
# not execute them).
# ---------------------------------------------------------------------------

	.text
	.globl spmv
	.type  spmv, @function
spmv:
	push	%rbx
	push	%r12

	# y is the first stack argument: at entry [rsp] = return address,
	# y at [rsp+8]; after two pushes rsp = entry_rsp - 16, so y is at
	# rsp + 24.
	mov	24(%rsp), %rbx		# rbx = y write cursor
	mov	%rdx, %r12		# r12 = rowptr (moving past first arg)

.Lrow:					# ---- per-row loop ----
	mov	(%r12), %rax		# rax = k = rowptr[i]      (row start)
	mov	8(%r12), %rsi		# rsi = rowptr[i+1]        (row end)
	add	$8, %r12		# advance rowptr cursor
	pxor	%xmm0, %xmm0		# acc[0] = 0.0   (SSE2)

.Lpair:					# process rows two nonzeros at a time
	mov	%rax, %r11
	add	$2, %r11
	cmp	%rsi, %r11
	jg	.Lone			# fewer than 2 elements left -> single
	# element k
	mov	(%rcx,%rax,8), %rdx	# idx  = col[k]
	movsd	(%r8,%rax,8), %xmm1	# t1   = val[k]
	mulsd	(%r9,%rdx,8), %xmm1	# t1  *= x[col[k]]
	# element k+1
	mov	8(%rcx,%rax,8), %r10	# idx2 = col[k+1]
	movsd	8(%r8,%rax,8), %xmm2	# t2   = val[k+1]
	mulsd	(%r9,%r10,8), %xmm2	# t2  *= x[col[k+1]]
	# accumulate (two independent chains break the addsd dependency)
	addsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	mov	%r11, %rax		# k += 2
	jmp	.Lpair

.Lone:					# leftover 0 or 1 element
	cmp	%rsi, %rax
	jge	.Lstore			# k >= row end -> nothing left
	mov	(%rcx,%rax,8), %rdx	# idx = col[k]
	movsd	(%r8,%rax,8), %xmm1	# t   = val[k]
	mulsd	(%r9,%rdx,8), %xmm1	# t  *= x[col[k]]
	addsd	%xmm1, %xmm0
	inc	%rax
	# no more elements possible after the pairs loop, so fall through

.Lstore:
	movsd	%xmm0, (%rbx)		# y[i] = s  (stored even for empty rows)
	add	$8, %rbx
	dec	%rdi			# i (counted down): nrows .. 0
	jg	.Lrow

	pop	%r12
	pop	%rbx
	ret

	.size spmv, .-spmv
