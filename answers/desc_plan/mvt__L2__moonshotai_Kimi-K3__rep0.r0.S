	.text
	.globl	mvt
	.type	mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# One row-major pass over A: per row i, dot(A[i,:], y_1) is accumulated
# for x1[i] while y_2[i] * A[i,:] is added into x2 in place; the latter,
# over all rows, yields x2 += A^T y_2.
#
# Register roles after entry:
#   rdi = remaining row count (decremented per row)
#   rsi = 8*n - 32   (signed offset of the last full 4-double block)
#   rdx = x2 base (fixed)          rcx = y_1 base (fixed)
#   r8  = y_2 cursor (row i reads (r8))
#   r9  = A row cursor (points at A[i,0] at row start)
#   r10 = S = 8*n = row length in bytes
#   r11 = x1 cursor (row i writes (r11))
#   rax = column byte offset within the row
#   ymm0 = packed dot accumulator (v0)
#   xmm1 = scalar tail dot accumulator (t)
#   ymm3 = broadcast y_2[i] (b)
# No callee-saved registers are touched; no calls; no stack frame.
mvt:
	movq	%rsi, %r11		# r11 = x1 cursor
	movq	%rdi, %r10
	shlq	$3, %r10		# r10 = S = 8*n
	leaq	-32(%r10), %rsi		# rsi = S - 32 (signed)

.Lrow_loop:
	# ---- per-row setup ----
	xorl	%eax, %eax		# rax = 0 = column byte offset
	vxorpd	%ymm0, %ymm0, %ymm0	# v0 = 0
	vxorpd	%xmm1, %xmm1, %xmm1	# t  = 0
	vbroadcastsd (%r8), %ymm3	# b = y_2[i] in all four lanes

	# ---- 4-doubles-per-iteration loop over full 256-bit blocks ----
.Lvec_test:
	cmpq	%rsi, %rax		# while rax <= S - 32 (signed)
	jg	.Ltail_test
	vmovupd	(%r9,%rax), %ymm4	# A[i, j..j+3]
	vmovupd	(%rcx,%rax), %ymm5	# y_1[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5	# A block * y_1 block
	vaddpd	%ymm5, %ymm0, %ymm0	# v0 += A*y_1
	vmovupd	(%rdx,%rax), %ymm6	# x2[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm5	# A block * b
	vaddpd	%ymm5, %ymm6, %ymm6	# x2 block + A*b
	vmovupd	%ymm6, (%rdx,%rax)	# store back to x2
	addq	$32, %rax
	jmp	.Lvec_test

	# ---- scalar remainder (0..3 doubles) ----
.Ltail_test:
	cmpq	%r10, %rax		# while rax < S
	jae	.Lrow_end
	vmovsd	(%r9,%rax), %xmm4	# A[i,j]
	vmulsd	(%rcx,%rax), %xmm4, %xmm5	# A[i,j] * y_1[j]
	vaddsd	%xmm5, %xmm1, %xmm1	# t += A[i,j]*y_1[j]
	vmovsd	(%rdx,%rax), %xmm6	# x2[j]
	vmulsd	%xmm3, %xmm4, %xmm5	# A[i,j] * y_2[i]
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%rdx,%rax)	# x2[j] += A[i,j] * y_2[i]
	addq	$8, %rax
	jmp	.Ltail_test

	# ---- end of row: reduce v0, fold in t and x1[i] ----
.Lrow_end:
	vextractf128 $1, %ymm0, %xmm2	# high 128 of v0
	vaddpd	%xmm2, %xmm0, %xmm0	# 2 partial sums in low 128
	vunpckhpd %xmm0, %xmm0, %xmm2	# high double -> low lane
	vaddsd	%xmm2, %xmm0, %xmm0	# single dot value
	vaddsd	%xmm1, %xmm0, %xmm0	# += scalar tail
	vaddsd	(%r11), %xmm0, %xmm0	# += current x1[i]
	vmovsd	%xmm0, (%r11)		# x1[i] += dot(A[i,:], y_1)

	# ---- advance cursors, loop over rows ----
	addq	$8, %r11		# next x1 element
	addq	$8, %r8			# next y_2 element
	addq	%r10, %r9		# next row of A
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
