/*
 * spmv: CSR sparse matrix-vector multiply  (y = A * x)
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 argument registers:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, [rsp+8] = y
 *
 * Register use inside the function:
 *   rdi : nrows (unchanged)
 *   rsi : i (row counter; ncols is dead and rsi is recycled)
 *   rdx : rowptr base (unchanged)
 *   rcx : col base (unchanged)
 *   r8  : val base (unchanged)
 *   r9  : x base (unchanged)
 *   r10 : k (index into col/val for the current row)
 *   r11 : row_end = rowptr[i+1]
 *   rax : scratch: first row_end - 4 (vector threshold), then col[k]
 *         in the tail, then reloaded with y for the final store
 *   ymm0: 4-wide accumulator, zeroed per row
 *   ymm2: col indices loaded 4 at a time
 *   ymm3: gather mask, rebuilt before every gather
 *   ymm4: gathered x values
 *   ymm5: val values, then product
 *
 * No callee-saved registers are used, no call is made, and rsp never
 * moves, so the incoming stack slot [rsp+8] for y stays valid
 * throughout and is re-read once per row for the store.
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	xor	%esi, %esi		# i = 0  (recycles rsi = ncols)

.Louter:
	cmp	%rdi, %rsi		# i >= nrows ?
	jge	.Lexit

	mov	(%rdx,%rsi,8), %r10	# k = rowptr[i]
	mov	8(%rdx,%rsi,8), %r11	# row_end = rowptr[i+1]
	vxorpd	%ymm0, %ymm0, %ymm0	# acc = 0.0
	lea	-4(%r11), %rax		# rax = row_end - 4 (vector threshold)

	/* ---- vector loop: 4 nonzeros per iteration ---- */
.Lvec:
	cmp	%rax, %r10		# k > row_end - 4 ?
	jg	.Lreduce

	vmovdqu	(%rcx,%r10,8), %ymm2	# col[k..k+3]
	vpcmpeqd %ymm3, %ymm3, %ymm3	# all-ones mask (gather clears it)
	vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4	# x[col[k..k+3]]
	vmovupd	(%r8,%r10,8), %ymm5	# val[k..k+3]
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	add	$4, %r10
	jmp	.Lvec

	/* ---- horizontal reduction of ymm0 into xmm0 ---- */
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* ---- scalar tail: 0-3 leftover nonzeros ---- */
.Ltail:
	cmp	%r11, %r10		# k >= row_end ?
	jge	.Lstore

	mov	(%rcx,%r10,8), %rax	# col[k]
	vmovsd	(%r9,%rax,8), %xmm1	# x[col[k]]
	vmulsd	(%r8,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$1, %r10
	jmp	.Ltail

	/* ---- store row result, next row ---- */
.Lstore:
	mov	8(%rsp), %rax		# y
	vmovsd	%xmm0, (%rax,%rsi,8)	# y[i] = s
	add	$1, %rsi
	jmp	.Louter

.Lexit:
	vzeroupper
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
