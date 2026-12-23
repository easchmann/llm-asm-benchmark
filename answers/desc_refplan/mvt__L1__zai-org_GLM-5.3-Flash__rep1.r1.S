# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Registers used:
#   rdi  n (constant, read only)
#   rsi  pointer to x1[i] (kept in sync with i)
#   rdx  x2
#   rcx  y_1
#   r8   pointer to y_2[i] (kept in sync with i)
#   r9   pointer to the current row of A; advances by 8*n per row
#   r10  row index i
#   r11  column index j
#   rax  n & -4 (vector iteration limit)
#   ymm2 accumulator for the x1 dot product of one row
#   ymm3 broadcast of y_2[i]
#   ymm0, ymm1 temporaries
#
# For each row i of A:  x1[i] += sum_j A[i][j]*y_1[j]
#                   and x2[j] += A[i][j]*y_2[j]
#
# One pass over A row by row. The vector part processes j in
# blocks of 4 up to n&-4, the scalar tail handles the rest and
# also n < 4 entirely (the vector loop simply does not run).

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n & -4
	mov	%rdi, %rax
	and	$-4, %rax

	# i = 0
	xor	%r10d, %r10d

.Lrow_loop:
	# zero the dot-product accumulator
	vxorpd	%ymm2, %ymm2, %ymm2

	# ymm3 = y_2[i] broadcast to all lanes
	vbroadcastsd	(%r8), %ymm3

	# ---- vector part: j = 0 .. rax step 4 ----
	xor	%r11d, %r11d
	cmp	%rax, %r11
	jae	.Lvec_done
.Lvec_loop:
	# ymm0 = A[i][j..j+3]
	vmovupd	(%r9,%r11,8), %ymm0

	# accumulate A * y_1[j..j+3] into ymm2
	vmulpd	(%rcx,%r11,8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# x2[j..j+3] += A * y_2[i]
	vmulpd	%ymm0, %ymm3, %ymm1
	vaddpd	(%rdx,%r11,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r11,8)

	add	$4, %r11
	cmp	%rax, %r11
	jb	.Lvec_loop
.Lvec_done:

	# ---- horizontal reduce of ymm2 into low double of xmm0 ----
	vextractf128	$0x1, %ymm2, %xmm0
	vaddpd	%xmm2, %xmm0, %xmm0
	vpermilpd	$0x1, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# ---- scalar tail part: j = (n & -4) .. n-1 ----
	mov	%rax, %r11
.Lscal_loop:
	cmp	%rdi, %r11
	jae	.Lscal_done

	# xmm1 = A[i][j]
	vmovsd	(%r9,%r11,8), %xmm1

	# x2[j] += A[i][j] * y_2[i]
	vmulsd	(%r8), %xmm1, %xmm2
	vaddsd	(%rdx,%r11,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r11,8)

	# sum += A[i][j] * y_1[j]
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	inc	%r11
	jmp	.Lscal_loop
.Lscal_done:

	# x1[i] += sum
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	# advance row pointer by 8*n bytes, y_2 and x1 by one element
	lea	(%r9,%rdi,8), %r9
	add	$8, %r8
	add	$8, %rsi

	inc	%r10
	cmp	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt
