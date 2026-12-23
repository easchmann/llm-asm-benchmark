	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 7th argument r is at 8(%rsp)

	mov	8(%rsp), %r10		# r10 = r
	mov	%rsi, %r12		# r12 = n (row count)
	mov	%r9, %r13		# r13 = p
	mov	%rcx, %r14		# r14 = s

	# r11 = m & -4 (multiple of 4 for vector part)
	mov	%rdi, %r11
	and	$-4, %r11

	# Clear s[0..m-1]
	vpxor	%ymm0, %ymm0, %ymm0

	# Vector clear: 4 doubles at a time
	mov	%r11, %rax
	shr	$2, %rax		# number of 4-element groups
	mov	%r14, %r15		# r15 = s pointer
	jmp	clear_s_vec_done
clear_s_vec:
	vmovdqu	%ymm0, (%r15)
	add	$32, %r15
	dec	%rax
	jnz	clear_s_vec
clear_s_vec_done:

	# Scalar tail clear
	mov	%rdi, %rax
	and	$3, %rax
	jmp	clear_s_tail_done
clear_s_tail:
	vmovsd	%xmm0, (%r15)
	add	$8, %r15
	dec	%rax
	jnz	clear_s_tail
clear_s_tail_done:

	# Main row loop
	jmp	row_loop_done
row_loop:
	# rdx = pointer to current row of A
	# r10 = pointer to r[i]
	# r8 = pointer to q[i]
	# r14 = s base, r13 = p base

	# Clear dot product accumulator
	vpxor	%ymm2, %ymm2, %ymm2

	# Load r[i] and broadcast
	vmovsd	%xmm0, (%r10)
	vbroadcastsd	%ymm3, %xmm0

	# Vector part: process 4 elements at a time
	mov	%r11, %rax
	shr	$2, %rax		# number of 4-element groups
	mov	%r14, %r15		# s pointer
	mov	%r13, %r16		# p pointer
	mov	%rdx, %r17		# A row pointer
	jmp	row_vec_done
row_vec:
	# Load A[i][j..j+3]
	vmovdqu	%ymm4, (%r17)
	# Load p[j..j+3]
	vmovdqu	%ymm5, (%r16)
	# ymm2 += A * p
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm2, %ymm2

	# s[j..j+3] += A * r[i]
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovdqu	%ymm5, (%r15)
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovdqu	%ymm4, (%r15)

	add	$32, %r17
	add	$32, %r16
	add	$32, %r15
	dec	%rax
	jnz	row_vec
row_vec_done:

	# Scalar tail
	mov	%rdi, %rax
	and	$3, %rax
	# Initialize scalar accumulator for dot product
	vxorpd	%xmm6, %xmm6, %xmm6
	jmp	row_tail_done
row_tail:
	# Load A[i][j]
	vmovsd	%xmm4, (%r17)
	# Load p[j]
	vmovsd	%xmm5, (%r16)
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm6

	# s[j] += A[i][j] * r[i]
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm5, (%r15)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15)

	add	$8, %r17
	add	$8, %r16
	add	$8, %r15
	dec	%rax
	jnz	row_tail
row_tail_done:

	# Reduce ymm2 to scalar
	# ymm2 = [d0,d1,d2,d3,d4,d5,d6,d7]
	vextractf128 $1, %ymm2, %xmm1	# xmm1 = [d4,d5,d6,d7]
	vaddpd	%xmm1, %xmm2, %xmm2	# xmm2 = [d0+d4, d1+d5, d2+d6, d3+d7]

	# Now sum the 4 doubles in xmm2
	# xmm2 = [e0, e1, e2, e3]
	movhlps	%xmm2, %xmm1		# xmm1 = [e2, e3, ...]
	vaddpd	%xmm2, %xmm1, %xmm2	# xmm2 = [e0+e2, e1+e3, ...]
	movhpd	%xmm2, %xmm1		# xmm1 = [e1+e3, ...]
	vaddsd	%xmm1, %xmm2, %xmm2	# xmm2 low = (e0+e2)+(e1+e3) = sum of all 8

	# Add the scalar tail accumulation
	vaddsd	%xmm6, %xmm2, %xmm2

	# Store to q[i]
	vmovsd	%xmm2, (%r8)

	# Advance pointers
	leaq	(%rdx, %rdi, 8), %rdx  # rdx += m*8
	add	$8, %r10
	add	$8, %r8
	dec	%r12
row_loop_done:
	cmp	$0, %r12
	jg	row_loop

	vzeroupper
	ret

	.size bicg, .-bicg
