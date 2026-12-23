# mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
#   x1 = x1 + A   y_1
#   x2 = x2 + A^T y_2
#
# A is n x n, row-major.  Everything is unaligned, so vmovupd/vmovsd are used.
#
# Registers (System V):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (advances row by row)
#   rax = n & ~3   (number of columns handled by the AVX loop)
#   r10 = row index i, r11 = column index j
#   ymm2 = 4-lane accumulator of row i dot y_1, ymm3 = y_2[i] broadcast
# Only caller-saved registers are used, no stack frame.

	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3

	xorl	%r10d, %r10d		# i = 0

.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2		# accumulator for x1[i]
	vbroadcastsd (%r8,%r10,8), %ymm3	# y_2[i] in all 4 lanes

	# ---- AVX loop over columns 0 .. rax-1 ----
	xorl	%r11d, %r11d			# j = 0
.Lvec:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r9,%r11,8), %ymm1		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm4		# y_1[j..j+3]
	vmulpd	%ymm4, %ymm1, %ymm4		# A * y_1
	vaddpd	%ymm4, %ymm2, %ymm2		# accumulate (x1 part)

	vmovupd	(%rdx,%r11,8), %ymm5		# x2[j..j+3]
	vmulpd	%ymm3, %ymm1, %ymm1		# A * y_2[i]
	vaddpd	%ymm5, %ymm1, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)		# x2[j..j+3] += A * y_2[i]  (A^T part)

	addq	$4, %r11
	jmp	.Lvec

	# ---- horizontal reduction of ymm2 -> xmm2[0] ----
.Lreduce:
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2		# sum now in every lane

	# ---- scalar tail: columns rax .. n-1 (also the whole row when n < 4) ----
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lrowtail
.Ls:
	vmovsd	(%r9,%r11,8), %xmm4		# A[i][j]
	vmovsd	(%rcx,%r11,8), %xmm5		# y_1[j]
	vmulsd	%xmm5, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2		# x1 part

	vmulsd	(%r8,%r10,8), %xmm4, %xmm5	# A[i][j] * y_2[i]
	vmovsd	(%rdx,%r11,8), %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%r11,8)		# x2[j] += ... (A^T part)

	incq	%r11
	cmpq	%rdi, %r11
	jl	.Ls

	# ---- x1[i] += sum, advance to next row ----
.Lrowtail:
	vmovsd	(%rsi,%r10,8), %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9		# r9 += n (next row of A)
	incq	%r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
