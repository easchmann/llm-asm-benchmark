# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1 += A * y_1 ; x2 += A^T * y_2
# GNU assembler, AT&T syntax, System V AMD64

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	mov	rax, rdi
	and	rax, -4			# rax = n & -4 (vector part length)
	xor	r10d, r10d		# i = 0
# r9 walks the rows of A, advancing by 8*n bytes per row

.Lrow:
	cmp	r10, rdi		# i < n ?
	jae	.Ldone

	vxorpd	ymm2, ymm2, ymm2	# dot product accumulator (row i . y_1)
	vbroadcastsd ymm3, QWORD PTR [r8 + r10*8]	# y_2[i] broadcast

	xor	r11d, r11d		# j = 0
.Lvec:
	cmp	r11, rax		# j < n & -4 ?
	jae	.Lvecend
	vmovupd	ymm4, [r9 + r11*8]		# A[i][j..j+3]
	vmulpd	ymm5, ymm4, ymm3		# A[i][j..j+3] * y_2[i]
	vmulpd	ymm1, ymm4, [rcx + r11*8]	# A[i][j..j+3] * y_1[j..j+3]
	vaddpd	ymm2, ymm2, ymm1
	vaddpd	ymm5, ymm5, [rdx + r11*8]	# x2[j..j+3] += ...
	vmovupd	[rdx + r11*8], ymm5
	add	r11, 4
	jmp	.Lvec
.Lvecend:
	# reduce ymm2 (four lanes) to a scalar in xmm0
	vhaddpd	ymm2, ymm2, ymm2
	vhaddpd	ymm2, ymm2, ymm2
	vextractf128 xmm0, ymm2, 1
	vaddsd	xmm0, xmm0, xmm2

	vxorpd	xmm1, xmm1, xmm1	# scalar tail accumulator
	mov	r11, rax		# j = n & -4
.Ltail:
	cmp	r11, rdi		# j < n ?
	jae	.Ltailend
	vmovsd	xmm4, [r9 + r11*8]		# A[i][j]
	vmulsd	xmm6, xmm4, xmm3		# A[i][j] * y_2[i]
	vmovsd	xmm5, [rdx + r11*8]		# x2[j]
	vaddsd	xmm5, xmm5, xmm6
	vmovsd	[rdx + r11*8], xmm5
	vmulsd	xmm4, xmm4, [rcx + r11*8]	# A[i][j] * y_1[j]
	vaddsd	xmm1, xmm1, xmm4
	inc	r11
	jmp	.Ltail
.Ltailend:
	vaddsd	xmm0, xmm0, xmm1
	vmovsd	xmm4, [rsi + r10*8]		# x1[i]
	vaddsd	xmm4, xmm4, xmm0
	vmovsd	[rsi + r10*8], xmm4

	lea	r9, [r9 + rdi*8]	# advance to next row of A
	inc	r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
