	.text
	.globl	spmv
	.type	spmv, @function
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# SysV ABI arguments:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, y at 8(%rsp) (7th argument, on stack)
#
# Register use (only caller-saved registers; no stack frame, no calls,
# so 8(%rsp) remains valid and no callee-saved register is touched):
#   rsi  = walking y pointer          (ncols is dead after entry)
#   rdx  = walking rowptr pointer
#   rdi  = remaining-rows countdown
#   rcx  = col base, r8 = val base, r9 = x base (constant)
#   r10  = j (current nonzero index, in elements)
#   r11  = j_end = rowptr[i+1]
#   rax  = scratch (j+4 bound test / col[j] in scalar loop)
#   ymm0 = 4-wide accumulator, ymm1 = gathered x then product,
#   ymm2 = vals, ymm3 = col indices, ymm4 = gather mask (all ones),
#   xmm5 = scalar remainder accumulator, xmm1 = scratch
#
spmv:
	movq	8(%rsp), %rsi		# rsi = y (walking pointer)
	testq	%rdi, %rdi
	jle	.Ldone			# defensive: nothing to do if nrows <= 0

# ---------------- outer loop over rows ----------------
	.p2align 4
.Lrow:
	movq	(%rdx), %r10		# j     = rowptr[i]
	movq	8(%rdx), %r11		# j_end = rowptr[i+1] (in-bounds: nrows+1 entries)
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator = 0
	vxorpd	%xmm5, %xmm5, %xmm5	# scalar remainder accumulator = 0

# ---------------- vector inner loop: 4 nonzeros per iteration ----------------
# runs while j + 4 <= j_end
	.p2align 4
.Lvec_check:
	leaq	4(%r10), %rax		# j + 4
	cmpq	%r11, %rax		# signed: j+4 > j_end ?
	jg	.Lrem_check
	vmovdqu	(%rcx,%r10,8), %ymm3	# ymm3 = col[j..j+3] (64-bit indices)
	vmovupd	(%r8,%r10,8), %ymm2	# ymm2 = val[j..j+3]
	vpcmpeqd %ymm4, %ymm4, %ymm4	# all-ones mask (integer compare is true
					# for ANY content, unlike vcmpeqpd which
					# is false for NaN==NaN); rebuilt before
					# each gather since gather clears it
	vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm1	# ymm1 = x[col[j..j+3]]
	vmulpd	%ymm2, %ymm1, %ymm1	# ymm1 = val * x
	vaddpd	%ymm1, %ymm0, %ymm0	# ymm0 += ymm1
	addq	$4, %r10		# j += 4
	jmp	.Lvec_check

# ---------------- scalar remainder loop: 0..3 (or all) leftover nonzeros ----------------
# runs while j < j_end
	.p2align 4
.Lrem_check:
	cmpq	%r11, %r10		# signed: j >= j_end ?
	jge	.Lreduce
	movq	(%rcx,%r10,8), %rax	# rax = col[j]
	vmovsd	(%r9,%rax,8), %xmm1	# xmm1 = x[col[j]]
	vmulsd	(%r8,%r10,8), %xmm1, %xmm1 # xmm1 = val[j] * x[col[j]]
	vaddsd	%xmm1, %xmm5, %xmm5	# xmm5 += xmm1
	addq	$1, %r10		# j += 1
	jmp	.Lrem_check

# ---------------- horizontal reduction and store y[i] ----------------
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1	# high 128 bits of ymm0
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 partial sums
	vunpckhpd %xmm0, %xmm0, %xmm1	# bring lane 1 down
	vaddsd	%xmm1, %xmm0, %xmm0	# scalar total of all 4 vector lanes
	vaddsd	%xmm5, %xmm0, %xmm0	# + remainder sum
	vmovsd	%xmm0, (%rsi)		# y[i] = sum (full overwrite)
	addq	$8, %rsi		# advance y pointer
	addq	$8, %rdx		# advance rowptr pointer
	subq	$1, %rdi		# one more row done
	jne	.Lrow

.Ldone:
	vzeroupper			# avoid AVX/SSE transition penalty in caller
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
