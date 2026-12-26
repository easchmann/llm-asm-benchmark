# ---------------------------------------------------------------------------
# spmv -- CSR sparse matrix - dense vector product, row-wise with AVX2 gather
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
# for (i = 0; i < nrows; i++) { double s = 0;
#   for (k = rowptr[i]; k < rowptr[i+1]; k++) s += val[k]*x[col[k]];
#   y[i] = s; }
# ---------------------------------------------------------------------------

	.text
	.globl spmv
	.type  spmv, @function
spmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r15

	mov	%rdx, %r12		# r12 = rowptr
	mov	%r9,  %r13		# r13 = x
	mov	40(%rsp), %rbx		# rbx = y  (entry rsp + ret + 4 pushes -> y at 40)
	xor	%r15, %r15		# r15 = i = 0

.Lrow:					# ---- per-row ----
	mov	(%r12,%r15,8), %rsi	# rsi = rowptr[i]     (row start index k)
	mov	8(%r12,%r15,8), %rdx	# rdx = rowptr[i+1]   (row end index)
	vxorpd	%xmm0, %xmm0, %xmm0	# ymm0 = row accumulator = 0
	vpxor	%xmm4, %xmm4, %xmm4	# xmm4 = tail accumulator = 0
	mov	%rsi, %rax		# rax = k

.Lvloop:				# vector part: 4 nonzeros per iteration
	lea	4(%rax), %r11
	cmp	%rdx, %r11
	jg	.Ltail			# fewer than 4 elements left -> scalar tail
	vmovupd	(%r8,%rax,8), %ymm1	# ymm1 = val[k..k+3]
	vmovupd	(%rcx,%rax,8), %ymm2	# ymm2 = col[k..k+3] (64-bit indices)
	vpcmpeqd %ymm3, %ymm3, %ymm3	# gather mask: all lanes active
	vgatherqpd %ymm3, (%r13,%ymm2,8), %ymm3   # ymm3 = x[col[k..k+3]]
	vmulpd	%ymm1, %ymm1, %ymm3	# ymm3 = val * xval
	vaddpd	%ymm3, %ymm0, %ymm0	# acc += ...
	mov	%r11, %rax
	jmp	.Lvloop

.Ltail:					# scalar tail: 0..3 remaining nonzeros
	cmp	%rdx, %rax
	jge	.Lreduce
	mov	(%rcx,%rax,8), %r10	# r10 = col[k]
	vmovsd	(%r13,%r10,8), %xmm5	# xmm5 = x[col[k]]
	vmulsd	(%r8,%rax,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# tail += val[k] * x[col[k]]
	inc	%rax
	jmp	.Ltail

.Lreduce:				# horizontal sum of 4 lanes of ymm0
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = [a2, a3]
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a0+a2, a1+a3]
	vhaddpd	%xmm0, %xmm0, %xmm0	# xmm0 lane0 = total sum
	vaddsd	%xmm4, %xmm0, %xmm0	# add scalar tail sum
	vmovsd	%xmm0, (%rbx)		# y[i] = s   (stored even for empty rows)
	add	$8, %rbx
	inc	%r15
	cmp	%rdi, %r15		# i < nrows ?
	jl	.Lrow

	pop	%r15
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size spmv, .-spmv
