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
	movq %rsi, %r11          # r11 = n
	movq %r11, %r12
	sarq $2, %r12
	sall $2, %r12
	movq %r12, %r11          # r11 = n_vec (largest multiple of 4 <= n)

	# Clear y (zero out all n elements)
	# Vector part: j from 0 to n_vec in steps of 4
	# Scalar part: j from n_vec to n in steps of 1

	# Zero a YMM register
	vpxor %ymm0, %ymm0

	# Clear y vector part
	movq $0, %r10            # j = 0
	cmpq %r11, %r10
	je .clear_y_vec_done     # if n_vec == 0, skip
.clear_y_vec_loop:
	vmovaps %ymm0, 8*(%r8, %r10)   # store 4 zero doubles at y[j..j+3]
	addq $4, %r10
	cmpq %r11, %r10
	jl .clear_y_vec_loop
.clear_y_vec_done:

	# Clear y scalar part: from n_vec to n
	movq %r11, %r10          # j = n_vec
	cmpq %rsi, %r10
	je .clear_y_done
.clear_y_scalar_loop:
	vmovsd %xmm0, 8*(%r8, %r10)    # store one zero double at y[j]
	addq $1, %r10
	cmpq %rsi, %r10
	jl .clear_y_scalar_loop
.clear_y_done:

	# Now main loop over m rows
	# rdi = remaining rows (starts at m)
	# rdx = pointer to current row of A (starts at A)
	# r9  = pointer to tmp[i] (starts at tmp)
	# For each row i:
	#   1. Compute s = dot product of A[i,*] and x
	#   2. Store s to tmp[i]
	#   3. For each j: y[j] += A[i][j] * s

	movq %rdi, %r13          # r13 = m (loop counter for rows)
	cmpq $0, %r13
	je .done

.row_loop:
	# ---- Compute dot product s = sum(A[i][j] * x[j]) for j = 0..n-1 ----
	vpxor %ymm0, %ymm0        # accumulator = 0
	movq $0, %r10             # j = 0
	cmpq %r11, %r10
	je .dot_scalar_start      # skip vector part if n_vec == 0

.dot_vec_loop:
	vmovupd 8*(%rdx, %r10), %ymm1      # load A[i][j..j+3]
	vmovupd 8*(%rcx, %r10), %ymm2      # load x[j..j+3]
	vmulpd  %ymm1, %ymm2, %ymm2         # product
	vaddpd  %ymm2, %ymm0, %ymm0         # accumulate
	addq $4, %r10
	cmpq %r11, %r10
	jl .dot_vec_loop

	# Combine 4 lanes of ymm0 into one scalar in xmm0
	# Upper 128 bits: xmm1
	# Lower 128 bits: xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd  %xmm0, %xmm1, %xmm0         # low+high 128-bit parts
	# Now xmm0 has [lane0+lane2, lane1+lane3]
	# Shuffle: get [lane1+lane3, lane0+lane2] into xmm1, then add
	movhlps %xmm0, %xmm1                # xmm1 = [lane1+lane3, lane1+lane3]
	vaddpd  %xmm0, %xmm1, %xmm0         # [sum, sum] -> we want just one sum
	# Actually: movhlps gives high quadword duplicated. Let me think again.
	# xmm0 = [a0+a2, a1+a3]
	# We want (a0+a2) + (a1+a3)
	# movhlps xmm1, xmm0: xmm1 = [a1+a3, a1+a3]
	# vaddpd xmm0, xmm1: xmm0 = [(a0+a2)+(a1+a3), (a0+a2)+(a1+a3)]
	# So xmm0[0] = total sum. Good.

.dot_scalar_start:
	# Scalar part of dot product: from n_vec to n
	cmpq %rsi, %r10
	je .dot_done

.dot_scalar_loop:
	vmovsd  8*(%rdx, %r10), %xmm1       # A[i][j]
	vmovsd  8*(%rcx, %r10), %xmm2       # x[j]
	vmulsd  %xmm2, %xmm1, %xmm1         # product
	vaddsd  %xmm1, %xmm0, %xmm0         # accumulate
	addq $1, %r10
	cmpq %rsi, %r10
	jl .dot_scalar_loop

.dot_done:
	# xmm0[0] = s (the dot product)

	# Store s to tmp[i]
	vmovsd  %xmm0, (%r9)

	# ---- Update y[j] += A[i][j] * s for j = 0..n-1 ----
	# Broadcast s to a full ymm register
	vbroadcastsd (%r9), %ymm3           # ymm3 = [s, s, s, s]

	# Vector part: j from 0 to n_vec in steps of 4
	movq $0, %r10
	cmpq %r11, %r10
	je .y_update_scalar_start

.y_update_vec_loop:
	vmovupd 8*(%rdx, %r10), %ymm1       # A[i][j..j+3]
	vmovupd 8*(%r8, %r10), %ymm2        # y[j..j+3]
	vmulpd  %ymm1, %ymm3, %ymm1         # A[i][j..j+3] * s
	vaddpd  %ymm2, %ymm1, %ymm2         # y + A*s
	vmovupd %ymm2, 8*(%r8, %r10)        # store back
	addq $4, %r10
	cmpq %r11, %r10
	jl .y_update_vec_loop

.y_update_scalar_start:
	# Scalar part: from n_vec to n
	cmpq %rsi, %r10
	je .row_done

.y_update_scalar_loop:
	vmovsd  8*(%rdx, %r10), %xmm1       # A[i][j]
	vmovsd  8*(%r8, %r10), %xmm2        # y[j]
	vmulsd  %xmm3, %xmm1, %xmm1         # A[i][j] * s
	vaddsd  %xmm2, %xmm1, %xmm2         # y + A*s
	vmovsd  %xmm2, 8*(%r8, %r10)        # store back
	addq $1, %r10
	cmpq %rsi, %r10
	jl .y_update_scalar_loop

.row_done:
	# Advance pointers
	movq %rsi, %r14
	sall $3, %r14                      # 8 * n
	addq %r14, %rdx                    # rdx += 8*n (next row)
	addq $8, %r9                       # r9 += 8 (next tmp)
	decq %r13
	cmpq $0, %r13
	jg .row_loop

.done:
	vzeroupper
	ret

	.size atax, .-atax
