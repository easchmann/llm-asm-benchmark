	.section .text
	.globl atax
	.type atax, @function

atax:
	# Arguments (System V ABI):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	# r10 = column index j
	# r11 = n rounded down to multiple of 4

	movq r11, rsi
	andq r11, $-4

	# Clear y vector part: store 4 zeros at a time
	vpxor ymm0, ymm0, ymm0
	movq r10, $0
	cmpq r10, r11
	jge .Lclear_v_done
.Lclear_v:
	vmovupd ymm0, (r8, r10, 8)
	addq r10, $4
	cmpq r10, r11
	jl .Lclear_v
.Lclear_v_done:

	# Clear y scalar part
	movq r10, r11
	cmpq r10, rsi
	jge .Lclear_s_done
.Lclear_s:
	vmovsd xmm0, (r8, r10, 8)
	incq r10
	cmpq r10, rsi
	jl .Lclear_s
.Lclear_s_done:

	# Main loop: for each row i
	cmpq rdi, $0
	jle .Ldone

.Lrow:
	# a. Dot product: tmp[i] = sum_j A[i][j] * x[j]
	vpxor ymm0, ymm0, ymm0		# vector accumulator = 0
	vpxor xmm1, xmm1, xmm1		# scalar accumulator = 0

	# Vector dot product
	movq r10, $0
	cmpq r10, r11
	jge .Ldv_done

.Ldv:
	vmovupd ymm2, (rdx, r10, 8)		# A[i][j..j+3]
	vmovupd ymm3, (rcx, r10, 8)		# x[j..j+3]
	vmulpd ymm4, ymm2, ymm3
	vaddpd ymm0, ymm0, ymm4
	addq r10, $4
	cmpq r10, r11
	jl .Ldv
.Ldv_done:

	# Reduce ymm0 to scalar
	vextracti128 xmm4, ymm0, 1		# xmm4 = upper 128 bits of ymm0
	vaddpd xmm5, xmm0, xmm4			# xmm5 = [a0+a2, a1+a3]
	# Add the two doubles in xmm5
	vpermilpd xmm6, xmm5, 1			# xmm6 = [a1+a3, a0+a2]
	vmovsd xmm7, xmm6				# xmm7 = a1+a3
	vaddsd xmm5, xmm5, xmm7			# xmm5 = (a0+a2) + (a1+a3)

	# Scalar dot product tail
	movq r10, r11
	cmpq r10, rsi
	jge .Lds_done

.Lds:
	vmovsd xmm2, (rdx, r10, 8)
	vmovsd xmm3, (rcx, r10, 8)
	vmulsd xmm4, xmm2, xmm3
	vaddsd xmm5, xmm5, xmm4
	incq r10
	cmpq r10, rsi
	jl .Lds
.Lds_done:

	# Store result to tmp[i]
	vmovsd (r9), xmm5
	addq r9, $8

	# c. Update y[j] += A[i][j] * s
	# Broadcast s from tmp[i-1] (the value we just stored)
	vbroadcastsd ymm5, (r9, -8)

	# Vector update
	movq r10, $0
	cmpq r10, r11
	jge .Luv_done

.Luv:
	vmovupd ymm2, (rdx, r10, 8)		# A[i][j..j+3]
	vmulpd ymm3, ymm2, ymm5			# A[i][j..j+3] * s
	vmovupd ymm4, (r8, r10, 8)		# y[j..j+3]
	vaddpd ymm4, ymm4, ymm3
	vmovupd (r8, r10, 8), ymm4		# store back
	addq r10, $4
	cmpq r10, r11
	jl .Luv
.Luv_done:

	# Scalar update
	movq r10, r11
	cmpq r10, rsi
	jge .Lus_done

.Lus:
	vmovsd xmm2, (rdx, r10, 8)
	vmulsd xmm3, xmm2, ymm5			# A[i][j] * s
	vmovsd xmm4, (r8, r10, 8)
	vaddsd xmm4, xmm4, xmm3
	vmovsd (r8, r10, 8), xmm4
	incq r10
	cmpq r10, rsi
	jl .Lus
.Lus_done:

	# Advance to next row: rdx += n*8
	movq r10, rsi
	shlq r10, $3
	addq rdx, r10

	# Decrement row counter
	decq rdi
	jnz .Lrow

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
