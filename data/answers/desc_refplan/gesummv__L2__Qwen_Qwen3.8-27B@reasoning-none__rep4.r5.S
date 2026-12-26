	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V, x86-64):
	# rdi = n
	# rsi = A (row-major n x n)
	# rdx = B (row-major n x n)
	# rcx = tmp
	# r8  = x
	# r9  = y
	# xmm0 = alpha
	# xmm1 = beta

	movq	%rdi, %r10		# r10 = n
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4

	movq	$0, %r11		# r11 = i (row index)
	movq	%rsi, %rsi		# rsi = current A row pointer
	movq	%rdx, %rdx		# rdx = current B row pointer

row_loop:
	cmpq	%r10, %r11
	je	.end_outer

	# Accumulators for this row (only low 128 bits will be used for the sum)
	vxorps	%xmm2, %xmm2, %xmm2	# xmm2 = 0 (A dot x partial)
	vxorps	%xmm3, %xmm3, %xmm3	# xmm3 = 0 (B dot x partial)

	# Vector part: process 4 columns at a time
	movq	$0, %r11		# r11 = j

vec_loop:
	cmpq	%rax, %r11
	je	.Lvec_done

	# Load x[j..j+3]
	lea	(%r8, %r11, 8), %r14
	vmovupd	(%r14), %xmm4		# xmm4 = x[j..j+3] (as 4 doubles, we only need 2 at a time but let's use 128-bit)

	# A row[j..j+3]
	lea	(%rsi, %r11, 8), %r15
	vmovupd	(%r15), %xmm5		# xmm5 = A row[j..j+3]

	# Multiply A row elements by x[j..j+3]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = A row * x[j..j+3]

	# Add to accumulator for A
	vaddpd	%xmm5, %xmm2, %xmm2	# xmm2 += A row * x[j..j+3]

	# B row[j..j+3]
	lea	(%rdx, %r11, 8), %r15
	vmovupd	(%r15), %xmm5		# xmm5 = B row[j..j+3]

	# Multiply B row elements by x[j..j+3]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = B row * x[j..j+3]

	# Add to accumulator for B
	vaddpd	%xmm5, %xmm3, %xmm3	# xmm3 += B row * x[j..j+3]

	addq	$4, %r11
	jmp	vec_loop

.Lvec_done:
	# Reduce both accumulators to scalars
	# For xmm2 (A sum): add upper double to lower double
	vextractf128	%xmm4, %xmm2, 1		# xmm4 = upper 64 bits of xmm2
	vaddpd	%xmm4, %xmm2, %xmm2	# xmm2 = lower 128 bits of (xmm2 + xmm4)
	
	# Now add the two doubles in xmm2
	movhpd	%xmm2, %xmm4		# xmm4 = upper 64 bits of xmm2
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2 = sum of all 4 A elements

	# For xmm3 (B sum): add upper double to lower double
	vextractf128	%xmm4, %xmm3, 1		# xmm4 = upper 64 bits of xmm3
	vaddpd	%xmm4, %xmm3, %xmm3	# xmm3 = lower 128 bits of (xmm3 + xmm4)
	
	# Now add the two doubles in xmm3
	movhpd	%xmm3, %xmm4		# xmm4 = upper 64 bits of xmm3
	vaddsd	%xmm4, %xmm3, %xmm3	# xmm3 = sum of all 4 B elements

	# Scalar part: j while j < n: add A[i][j]*x[j] and B[i][j]*x[j]
.Lscalar_loop:
	cmpq	%r10, %r11
	je	.Lscalar_done

	# Load x[j]
	lea	(%r8, %r11, 8), %r14
	vmovsd	(%r14), %xmm4		# xmm4 = x[j]

	# A[i][j] * x[j]
	lea	(%rsi, %r11, 8), %r15
	vmovsd	(%r15), %xmm5		# xmm5 = A[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = A[i][j] * x[j]
	vaddpd	%xmm5, %xmm2, %xmm2	# xmm2 += A[i][j] * x[j]

	# B[i][j] * x[j]
	lea	(%rdx, %r11, 8), %r15
	vmovsd	(%r15), %xmm5		# xmm5 = B[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = B[i][j] * x[j]
	vaddpd	%xmm5, %xmm3, %xmm3	# xmm3 += B[i][j] * x[j]

	addq	$1, %r11
	jmp	.Lscalar_loop

.Lscalar_done:
	# Store tmp[i] = A sum
	lea	(%rcx, %r11, 8), %r14
	vmovsd	%xmm2, (%r14)

	# y[i] = alpha * A_sum + beta * B_sum
	vmulsd	%xmm0, %xmm2, %xmm5	# xmm5 = alpha * A_sum
	vmulsd	%xmm1, %xmm3, %xmm3	# xmm3 = beta * B_sum
	vaddsd	%xmm3, %xmm5, %xmm5	# xmm5 = alpha*A_sum + beta*B_sum

	lea	(%r9, %r11, 8), %r14
	vmovsd	%xmm5, (%r14)

	# Advance row pointers by 8 * n
	movq	%r10, %r15
	imulq	$8, %r15
	addq	%r15, %rsi
	addq	%r15, %rdx

	addq	$1, %r11
	jmp	row_loop

.end_outer:
	vzeroupper
	ret

	.size gesummv, .-gesummv
