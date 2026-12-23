	.text
	.globl atax
	.type atax, @function
	.align 16
atax:
	# Arguments (System V):
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = x
	#   r8  = y
	#   r9  = tmp

	# Compute n_vec = n & -4 (rounded down to multiple of 4)
	movq %rsi, %r11
	shr $2, %r11
	sal $2, %r11
	# r11 = n_vec (largest multiple of 4 <= n)

	# Clear y (zero out all n elements)
	# Vector part: j from 0 to n_vec in steps of 4
	# Scalar part: j from n_vec to n in steps of 1

	# Zero a YMM register
	vpxor %ymm0, %ymm0, %ymm0

	# Clear y vector part
	movq $0, %r10
	cmpq %r11, %r10
	je .clear_y_vec_done
.clear_y_vec_loop:
	vmovupd %ymm0, 8*(%r8, %r10)
	addq $4, %r10
	cmpq %r11, %r10
	jl .clear_y_vec_loop
.clear_y_vec_done:

	# Clear y scalar part: from n_vec to n
	movq %r11, %r10
	cmpq %rsi, %r10
	je .clear_y_done
.clear_y_scalar_loop:
	vmovsd %xmm0, 8*(%r8, %r10)
	addq $1, %r10
	cmpq %rsi, %r10
	jl .clear_y_scalar_loop
.clear_y_done:

	# Now main loop over m rows
	# rsi = remaining rows (starts at m, which is in rdi)
	# rdx = pointer to current row of A (starts at A)
	# r9  = pointer to tmp[i] (starts at tmp)
	# r11 = n_vec

	cmpq $0, %rsi
	je .done

.row_loop:
	# ---- Compute dot product s = sum(A[i][j] * x[j]) for j = 0..n-1 ----
	vpxor %ymm0, %ymm0, %ymm0
	movq $0, %r10
	cmpq %r11, %r10
	je .dot_scalar_start

.dot_vec_loop:
	vmovupd 8*(%rdx, %r10), %ymm1
	vmovupd 8*(%rcx, %r10), %ymm2
	vmulpd  %ymm1, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm0, %ymm0
	addq $4, %r10
	cmpq %r11, %r10
	jl .dot_vec_loop

	# Combine 4 lanes of ymm0 into one scalar in xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd  %xmm0, %xmm1, %xmm0
	# Now xmm0 has [lane0+lane2, lane1+lane3]
	movhlps %xmm0, %xmm1
	vaddpd  %xmm0, %xmm1, %xmm0
	# xmm0[0] = total sum

.dot_scalar_start:
	cmpq %rsi, %r10
	je .dot_done

.dot_scalar_loop:
	vmovsd  8*(%rdx, %r10), %xmm1
	vmovsd  8*(%rcx, %r10), %xmm2
	vmulsd  %xmm2, %xmm1, %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0
	addq $1, %r10
	cmpq %rsi, %r10
	jl .dot_scalar_loop

.dot_done:
	# xmm0[0] = s

	# Store s to tmp[i]
	vmovsd  %xmm0, (%r9)

	# ---- Update y[j] += A[i][j] * s for j = 0..n-1 ----
	vbroadcastsd (%r9), %ymm3

	# Vector part: j from 0 to n_vec in steps of 4
	movq $0, %r10
	cmpq %r11, %r10
	je .y_update_scalar_start

.y_update_vec_loop:
	vmovupd 8*(%rdx, %r10), %ymm1
	vmovupd 8*(%r8, %r10), %ymm2
	vmulpd  %ymm1, %ymm3, %ymm1
	vaddpd  %ymm2, %ymm1, %ymm2
	vmovupd %ymm2, 8*(%r8, %r10)
	addq $4, %r10
	cmpq %r11, %r10
	jl .y_update_vec_loop

.y_update_scalar_start:
	cmpq %rsi, %r10
	je .row_done

.y_update_scalar_loop:
	vmovsd  8*(%rdx, %r10), %xmm1
	vmovsd  8*(%r8, %r10), %xmm2
	vmulsd  %xmm3, %xmm1, %xmm1
	vaddsd  %xmm2, %xmm1, %xmm2
	vmovsd  %xmm2, 8*(%r8, %r10)
	addq $1, %r10
	cmpq %rsi, %r10
	jl .y_update_scalar_loop

.row_done:
	# Advance pointers
	movq %rsi, %r10
	sal $3, %r10
	addq %r10, %rdx
	addq $8, %r9
	decq %rsi
	cmpq $0, %rsi
	jg .row_loop

.done:
	vzeroupper
	ret

	.size atax, .-atax
