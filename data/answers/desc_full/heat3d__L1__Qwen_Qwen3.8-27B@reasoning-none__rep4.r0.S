	.globl	heat3d
	.text
	.p2align	4
heat3d:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp
	sub	rsp, 16
	mov	qword ptr [rbp-16], rsi   # n
	mov	qword ptr [rbp-8], rdi    # tsteps (will be reused)
	# args: rdi=tsteps, rsi=n, rdx=A, rcx=B
	mov	r14, rdx    # A
	mov	r15, rcx    # B
	mov	r12, rsi    # n
	mov	r13, rdi    # tsteps

	# constants
	movsd	xmm0, .LC0   # 0.125

	# loop tsteps times
	# each tstep: 
	#   pass1: B[i][j][k] = A[i][j][k] + 0.125*(dx2+dy2+dz2)
	#   pass2: A[i][j][k] = B[i][j][k] + 0.125*(dx2+dy2+dz2)

	# We'll use a triple nested loop for interior points.
	# i from 1 to n-2, j from 1 to n-2, k from 1 to n-2
	# index = (i*n + j)*n + k

	# Let's precompute n as a 64-bit value for address computation.
	# We'll use register-based indexing.

	# For efficiency, let's think about it differently.
	# For each tstep:
	#   For i in 1..n-2:
	#     For j in 1..n-2:
	#       For k in 1..n-2:
	#         idx = (i*n+j)*n+k
	#         center = A[idx]
	#         up = A[idx+1]          (i+1)
	#         down = A[idx-1]        (i-1)
	#         right = A[idx+n]       (j+1)
	#         left = A[idx-n]        (j-1)
	#         fwd = A[idx+n*n]       (k+1)
	#         back = A[idx-n*n]      (k-1)
	#         
	#         Actually, let me re-check the indexing.
	#         (i,j,k) is at (i*n + j)*n + k = i*n^2 + j*n + k
	#         (i+1,j,k) is at (i+1)*n^2 + j*n + k = idx + n^2
	#         (i-1,j,k) is at idx - n^2
	#         (i,j+1,k) is at i*n^2 + (j+1)*n + k = idx + n
	#         (i,j-1,k) is at idx - n
	#         (i,j,k+1) is at i*n^2 + j*n + (k+1) = idx + 1
	#         (i,j,k-1) is at idx - 1

	# So we need n^2. Let's compute it.

	# Precompute n^2
	mov	rax, r12
	mul	rax, r12    # rax = n^2
	mov	r11, rax    # r11 = n^2

.Ltstep:
	# Pass 1: compute B from A
	mov	r8, 1       # i = 1
.Li_loop1:
	cmp	r8, r12
	ja	.Lend_i1
	mov	r9, r8
	mul	r9, r12     # r9 = i*n
	add	r9, r12     # r9 = (i+1)*n  ... actually we need base = i*n^2
	# Let's compute base_i = i * n^2
	mov	r9, r8
	mul	r9, r11     # r9 = i * n^2
	mov	r10, r9     # save base_i
	mov	r8, 1       # j = 1
.Lj_loop1:
	cmp	r8, r12
	ja	.Lnext_i1
	# j = r8
	mov	r10, r9     # base_i
	mov	rax, r8
	mul	rax, r12    # rax = j*n
	add	rax, r10    # rax = i*n^2 + j*n
	mov	r10, rax    # r10 = base_ij = i*n^2 + j*n
	mov	r8, 1       # k = 1
.Lk_loop1:
	cmp	r8, r12
	ja	.Lnext_j1
	# k = r8
	# idx = r10 + r8
	mov	rax, r10
	add	rax, r8     # rax = idx

	# Load 7 values from A
	movsd	xmm1, [r14, rax]          # center
	movsd	xmm2, [r14, rax, r11]     # i+1 (up)
	movsd	xmm3, [r14, rax, -r11]    # i-1 (down)
	movsd	xmm4, [r14, rax, r12]     # j+1 (right)
	movsd	xmm5, [r14, rax, -r12]    # j-1 (left)
	movsd	xmm6, [r14, rax, 1]       # k+1 (fwd)
	movsd	xmm7, [r14, rax, -1]      # k-1 (back)

	# dx2 = up - 2*center + down
	# dy2 = right - 2*center + left
	# dz2 = fwd - 2*center + back
	# B = center + 0.125*(dx2+dy2+dz2)

	# Compute dx2 = xmm2 - 2*xmm1 + xmm3
	movsd	xmm8, xmm1
	addsd	xmm8, xmm1    # 2*center
	movsd	xmm9, xmm2
	subsd	xmm9, xmm8    # up - 2*center
	addsd	xmm9, xmm3    # dx2

	# dy2 = xmm4 - 2*center + xmm5
	movsd	xmm8, xmm1
	addsd	xmm8, xmm1    # 2*center (reusing)
	movsd	xmm10, xmm4
	subsd	xmm10, xmm8   # right - 2*center
	addsd	xmm10, xmm5   # dy2

	# dz2 = xmm6 - 2*center + xmm7
	movsd	xmm8, xmm1
	addsd	xmm8, xmm1    # 2*center
	movsd	xmm11, xmm6
	subsd	xmm11, xmm8   # fwd - 2*center
	addsd	xmm11, xmm7   # dz2

	# sum = dx2 + dy2 + dz2
	addsd	xmm9, xmm10
	addsd	xmm9, xmm11

	# sum * 0.125
	mulsd	xmm9, xmm0

	# B = center + sum*0.125
	addsd	xmm9, xmm1

	# Store to B
	movsd	[r15, rax], xmm9

	# Next k
	inc	r8
	jmp	.Lk_loop1

.Lnext_j1:
	# Next j
	inc	r8
	jmp	.Lj_loop1

.Lnext_i1:
	# Next i
	inc	r8
	jmp	.Li_loop1

.Lend_i1:
	# Pass 2: compute A from B
	mov	r8, 1       # i = 1
.Li_loop2:
	cmp	r8, r12
	ja	.Lend_i2
	mov	r9, r8
	mul	r9, r11     # r9 = i * n^2
	mov	r10, r9     # save base_i
	mov	r8, 1       # j = 1
.Lj_loop2:
	cmp	r8, r12
	ja	.Lnext_i2
	# j = r8
	mov	rax, r8
	mul	rax, r12    # rax = j*n
	add	rax, r10    # rax = i*n^2 + j*n
	mov	r10, rax    # r10 = base_ij
	mov	r8, 1       # k = 1
.Lk_loop2:
	cmp	r8, r12
	ja	.Lnext_j2
	# k = r8
	mov	rax, r10
	add	rax, r8     # rax = idx

	# Load 7 values from B
	movsd	xmm1, [r15, rax]          # center
	movsd	xmm2, [r15, rax, r11]     # i+1
	movsd	xmm3, [r15, rax, -r11]    # i-1
	movsd	xmm4, [r15, rax, r12]     # j+1
	movsd	xmm5, [r15, rax, -r12]    # j-1
	movsd	xmm6, [r15, rax, 1]       # k+1
	movsd	xmm7, [r15, rax, -1]      # k-1

	# dx2
	movsd	xmm8, xmm1
	addsd	xmm8, xmm1
	movsd	xmm9, xmm2
	subsd	xmm9, xmm8
	addsd	xmm9, xmm3

	# dy2
	movsd	xmm8, xmm1
	addsd	xmm8, xmm1
	movsd	xmm10, xmm4
	subsd	xmm10, xmm8
	addsd	xmm10, xmm5

	# dz2
	movsd	xmm8, xmm1
	addsd	xmm8, xmm1
	movsd	xmm11, xmm6
	subsd	xmm11, xmm8
	addsd	xmm11, xmm7

	addsd	xmm9, xmm10
	addsd	xmm9, xmm11
	mulsd	xmm9, xmm0
	addsd	xmm9, xmm1

	movsd	[r14, rax], xmm9

	inc	r8
	jmp	.Lk_loop2

.Lnext_j2:
	inc	r8
	jmp	.Lj_loop2

.Lnext_i2:
	inc	r8
	jmp	.Li_loop2

.Lend_i2:
	# Next tstep
	dec	r13
	jg	.Ltstep

	add	rsp, 16
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.section	.rodata
.LC0:
	.long	0x3f800000          # lower 32 bits of 0.125
	.long	0x0                 # upper 32 bits
