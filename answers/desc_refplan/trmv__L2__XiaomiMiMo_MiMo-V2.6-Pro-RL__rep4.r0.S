/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Computes y = L*x with L an n x n lower triangular matrix (row-major,
 * only entries j <= i are read).
 *
 * System V AMD64:  rdi = n, rsi = L, rdx = x, rcx = y
 * Only volatile registers are used; nothing is kept on the stack.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xor	%r8, %r8		# i = 0

.Lrow:
	cmp	%rdi, %r8		# for (i = 0; i < n; ++i)
	jge	.Ldone

	lea	1(%r8), %r10		# r10 = i + 1  (live entries of row i)
	mov	%r10, %r11
	and	$-4, %r11		# r11 = (i+1) & -4 : columns handled 4 at a time
	mov	%r11, %rax
	and	$-8, %rax		# rax = (i+1) & -8 : columns handled 8 at a time

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator A (lanes 0..3)
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator B (lanes 0..3)

	xor	%r9, %r9		# j = 0
	cmp	%rax, %r9
	jge	.Lv4chk
.Lv8:
	vmovupd	(%rsi,%r9,8), %ymm1		# A += L[i][j..j+3] * x[j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	32(%rsi,%r9,8), %ymm3		# B += L[i][j+4..j+7] * x[j+4..j+7]
	vmulpd	32(%rdx,%r9,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	add	$8, %r9
	cmp	%rax, %r9
	jl	.Lv8

.Lv4chk:
	cmp	%r11, %r9		# one leftover block of 4 columns?
	jge	.Lsum
.Lv4:
	vmovupd	(%rsi,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r9			# here j == r11 by construction

.Lsum:
	vaddpd	%ymm2, %ymm0, %ymm0	# merge the two accumulators
	vextractf128	$1, %ymm0, %xmm1	# horizontal sum of the 4 lanes
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$1, %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0[0] = sum over j < r11

	cmp	%r10, %r9		# scalar tail: j = r11 .. i
	jge	.Lstore
.Lsca:
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r9
	cmp	%r10, %r9
	jl	.Lsca

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum

	lea	(%rsi,%rdi,8), %rsi	# next row: L += 8*n
	inc	%r8
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
