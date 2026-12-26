# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Registers used:
#   rdi  n (constant, read only)
#   rsi  output pointer front of x1 (kept in sync with i)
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
	mov	rax, rdi
	and	rax, -4

	# i = 0
	xor	r10d, r10d

.Lrow_loop:
	# zero the dot-product accumulator
	vxorpd	ymm2, ymm2, ymm2

	# ymm3 = y_2[i] broadcast to all lanes
	vbroadcastsd ymm3, qword ptr [r8]

	# ---- vector part: j = 0 .. rax step 4 ----
	xor	r11d, r11d
	cmp	r11, rax
	jae	.Lvec_done
.Lvec_loop:
	# ymm0 = A[i][j..j+3]
	vmovupd	ymm0, [r9 + r11*8]

	# accumulate A * y_1[j..j+3] into ymm2
	vmulpd	ymm1, ymm0, [rcx + r11*8]
	vaddpd	ymm2, ymm2, ymm1

	# x2[j..j+3] += A * y_2[i]
	vmulpd	ymm1, ymm0, ymm3
	vaddpd	ymm1, ymm1, [rdx + r11*8]
	vmovupd	[rdx + r11*8], ymm1

	add	r11, 4
	cmp	r11, rax
	jb	.Lvec_loop
.Lvec_done:

	# ---- horizontal reduce of ymm2 into low double of xmm0 ----
	vextractf128 xmm0, ymm2, 0x1
	vaddpd	xmm0, xmm0, xmm2
	vpermilpd xmm1, xmm0, 0x1
	vaddpd	xmm0, xmm0, xmm1

	# ---- scalar tail part: j = (n & -4) .. n-1 ----
	mov	r11, rax
.Lscal_loop:
	cmp	r11, rdi
	jae	.Lscal_done

	# xmm1 = A[i][j]
	vmovsd	xmm1, [r9 + r11*8]

	# x2[j] += A[i][j] * y_2[i]
	vmulsd	xmm2, xmm1, [r8]
	vaddsd	xmm2, xmm2, [rdx + r11*8]
	vmovsd	[rdx + r11*8], xmm2

	# sum += A[i][j] * y_1[j]
	vmulsd	xmm1, xmm1, [rcx + r11*8]
	vaddsd	xmm0, xmm0, xmm1

	inc	r11
	jmp	.Lscal_loop
.Lscal_done:

	# x1[i] += sum
	vaddsd	xmm0, xmm0, [rsi]
	vmovsd	[rsi], xmm0

	# advance row pointer by 8*n bytes, y_2 and x1 by one element
	lea	r9, [r9 + rdi*8]
	add	r8, 8
	add	rsi, 8

	inc	r10
	cmp	r10, rdi
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt
