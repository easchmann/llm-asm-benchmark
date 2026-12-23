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

	movq %rsi, %r11
	andq $-4, %r11

	# Clear y vector part: store 4 zeros at a time
	vpxor %ymm0, %ymm0, %ymm0
	movq $0, %r10
	cmpq %r11, %r10
	jge .Lclear_v_done
.Lclear_v:
	vmovupd %ymm0, 8(%r8, %r10)
	addq $4, %r10
	cmpq %r11, %r10
	jl .Lclear_v
.Lclear_v_done:

	# Clear y scalar part
	movq %r11, %r10
	cmpq %rsi, %r10
	jge .Lclear_s_done
.Lclear_s:
	vmovsd %xmm0, 8(%r8, %r10)
	incq %r10
	cmpq %rsi, %r10
	jl .Lclear_s
.Lclear_s_done:

	# Main loop: for each row i
	cmpq $0, %rdi
	jle .Ldone

.Lrow:
	# a. Dot product: tmp[i] = sum_j A[i][j] * x[j]
	vpxor %ymm0, %ymm0, %ymm0		# vector accumulator = 0
	vpxor %xmm1, %xmm1, %xmm1		# scalar accumulator = 0

	# Vector dot product
	movq $0, %r10
	cmpq %r11, %r10
	jge .Ldv_done

.Ldv:
	vmovupd 8(%rdx, %r10), %ymm2		# A[i][j..j+3]
	vmovupd 8(%rcx, %r10), %ymm3		# x[j..j+3]
	vmulpd %ymm2, %ymm3, %ymm4
	vaddpd %ymm0, %ymm4, %ymm0
	addq $4, %r10
	cmpq %r11, %r10
	jl .Ldv
.Ldv_done:

	# Reduce ymm0 to scalar
	vextracti128 $1, %ymm0, %xmm4		# xmm4 = upper 128 bits of ymm0
	vaddpd %xmm0, %xmm4, %xmm5			# xmm5 = [a0+a2, a1+a3]
	# Add the two doubles in xmm5
	vpermilpd $1, %xmm5, %xmm6			# xmm6 = [a1+a3, a0+a2]
	vmovsd %xmm6, %xmm7				# xmm7 = a1+a3
	vaddsd %xmm5, %xmm7, %xmm5		# xmm5 = (a0+a2) + (a1+a3)

	# Scalar dot product tail
	movq %r11, %r10
	cmpq %rsi, %r10
	jge .Lds_done

.Lds:
	vmovsd 8(%rdx, %r10), %xmm2
	vmovsd 8(%rcx, %r10), %xmm3
	vmulsd %xmm2, %xmm3, %xmm4
	vaddsd %xmm5, %xmm4, %xmm5
	incq %r10
	cmpq %rsi, %r10
	jl .Lds
.Lds_done:

	# Store result to tmp[i]
	vmovsd %xmm5, (%r9)
	addq $8, %r9

	# c. Update y[j] += A[i][j] * s
	# Broadcast s from tmp[i-1] (the value we just stored)
	vbroadcastsd -8(%r9), %ymm5

	# Vector update
	movq $0, %r10
	cmpq %r11, %r10
	jge .Luv_done

.Luv:
	vmovupd 8(%rdx, %r10), %ymm2		# A[i][j..j+3]
	vmulpd %ymm2, %ymm5, %ymm3		# A[i][j..j+3] * s
	vmovupd 8(%r8, %r10), %ymm4		# y[j..j+3]
	vaddpd %ymm4, %ymm3, %ymm4
	vmovupd %ymm4, 8(%r8, %r10)		# store back
	addq $4, %r10
	cmpq %r11, %r10
	jl .Luv
.Luv_done:

	# Scalar update
	movq %r11, %r10
	cmpq %rsi, %r10
	jge .Lus_done

.Lus:
	vmovsd 8(%rdx, %r10), %xmm2
	vmulsd %xmm2, %xmm5, %xmm3		# A[i][j] * s
	vmovsd 8(%r8, %r10), %xmm4
	vaddsd %xmm4, %xmm3, %xmm4
	vmovsd %xmm4, 8(%r8, %r10)
	incq %r10
	cmpq %rsi, %r10
	jl .Lus
.Lus_done:

	# Advance to next row: rdx += n*8
	movq %rsi, %r10
	shlq $3, %r10
	addq %r10, %rdx

	# Decrement row counter
	decq %rdi
	jnz .Lrow

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
