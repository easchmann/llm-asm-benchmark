	.text
	.globl	mvt
	.type	mvt, @function
	.align	16
mvt:
	# System V arguments:
	#   %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
	#
	# Only caller-saved registers are used, so nothing is saved on the stack.
	#   %rax = n & ~3        (length of the vectorized part of a row)
	#   %r9  = pointer to the current row of A   (advances by 8*n bytes per row)
	#   %r10 = row index i
	#   %r11 = column index j
	#   %ymm2 = 4-lane accumulator of the row dot product with y_1
	#   %ymm3 = y_2[i] broadcast to all 4 lanes
	#   %ymm0, %ymm1, %ymm4, %ymm5 = temporaries

	mov	%rdi, %rax
	and	$-4, %rax		# rax = n & ~3
	xor	%r10, %r10		# i = 0

row_loop:
	cmp	%rdi, %r10
	jge	done			# i < n ?

	vpxor	%ymm2, %ymm2, %ymm2	# clear the row accumulator
	vbroadcastsd	(%r8, %r10, 8), %ymm3	# y_2[i] -> all lanes
	xor	%r11, %r11		# j = 0

	# ---- vectorized part: j = 0 .. (n & ~3) - 1, step 4 ----
vector_loop:
	cmp	%rax, %r11
	jge	vector_done

	vmovupd	(%r9, %r11, 8), %ymm0		# A[i][j .. j+3]
	vmovupd	(%rcx, %r11, 8), %ymm1		# y_1[j .. j+3]
	vmulpd	%ymm1, %ymm0, %ymm4		# A * y_1
	vaddpd	%ymm4, %ymm2, %ymm2		# accumulate into the row sum

	vmulpd	%ymm3, %ymm0, %ymm4		# A * y_2[i]
	vmovupd	(%rdx, %r11, 8), %ymm5		# x2[j .. j+3]
	vaddpd	%ymm4, %ymm5, %ymm5		#   + A * y_2[i]
	vmovupd	%ymm5, (%rdx, %r11, 8)

	add	$4, %r11
	jmp	vector_loop

vector_done:
	# horizontally reduce the 4 lanes of %ymm2 into lane 0
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	# xmm2[0] = sum of the vector part

	# ---- scalar tail: j = (n & ~3) .. n-1 ----
scalar_loop:
	cmp	%rdi, %r11
	jge	scalar_done

	vmovsd	(%r9, %r11, 8), %xmm0		# A[i][j]
	vmovsd	(%rcx, %r11, 8), %xmm1		# y_1[j]
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2		# row sum

	vmulsd	%xmm3, %xmm0, %xmm1		# A[i][j] * y_2[i]
	vmovsd	(%rdx, %r11, 8), %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx, %r11, 8)		# x2[j] += ...

	inc	%r11
	jmp	scalar_loop

scalar_done:
	# x1[i] += row sum
	vmovsd	(%rsi, %r10, 8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi, %r10, 8)

	lea	(%r9, %rdi, 8), %r9	# advance to the next row of A
	inc	%r10
	jmp	row_loop

done:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
