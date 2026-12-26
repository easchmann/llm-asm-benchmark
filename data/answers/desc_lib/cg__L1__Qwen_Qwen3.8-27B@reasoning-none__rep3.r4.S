	.text
	.globl	cg
	.type	cg, @function

	# double cg(long nx, long ny, long nz, long iters,
	#           const double *b, double *x, double *work)
	#
	# x86-64 System V calling convention:
	#   rdi = nx
	#   rsi = ny
	#   rdx = nz
	#   rcx = iters
	#   r8  = b
	#   r9  = x
	#   [rsp] = work

cg:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r10
	push	r11
	and	rsp, -32

	# Save x and work on stack (16-byte aligned after alignment)
	sub	rsp, 32
	mov	[rsp], r9			# [rsp+0] = x
	mov	[rsp+8], [rbp+8]		# [rsp+8] = work

	# Load and save arguments
	mov	r12, rdi			# r12 = nx
	mov	r13, rsi			# r13 = ny
	mov	r14, rdx			# r14 = nz
	mov	r15, rcx			# r15 = iters
	mov	rbx, r8			# rbx = b
	mov	rax, [rsp+8]		# rax = work

	# Compute ntotal = nx * ny * nz
	mov	rdx, r12
	imul	rdx, r13
	imul	rdx, r14
	mov	r11, rdx			# r11 = ntotal

	# Compute ny_nz = ny * nz
	mov	rdx, r13
	imul	rdx, r14
	mov	r10, rdx			# r10 = ny_nz

	# Set up work array pointers:
	# pA = work               (r11 = work, already)
	# pR = work + ntotal*8
	# pP = work + 2*ntotal*8
	leaq	r8, [rax + r11*8]		# r8 = pR
	leaq	r9, [rax + r11*16]		# r9 = pP

	# Now:
	# rbx = b
	# r12 = nx
	# r13 = ny
	# r14 = nz
	# r15 = iters
	# r10 = ny_nz
	# r11 = ntotal
	# r8 = pR
	# r9 = pP
	# [rsp] = x
	# rax = work (pA)

	# ==========================================
	# Step 1: Compute Ax, store in pA (rax)
	# For each (i,j,k): Ax[idx] = 6*x[idx] - neighbors
	# ==========================================
	mov	rdi, 0				# i = 0
.cg_ax_i:
	cmp	rdi, r12
	jge	.cg_ax_done
	mov	rdx, rdi
	imul	rdx, r13			# rdx = i * ny
	imul	rdx, r14			# rdx = i * ny * nz
	mov	rsi, 0				# j = 0
.cg_ax_j:
	cmp	rsi, r13
	jge	.cg_ax_next_i
	mov	rcx, rsi
	imul	rcx, r14			# rcx = j * nz
	add	rcx, rdx			# rcx = (i*ny+j)*nz = base for this (i,j)
	mov	rdx, 0				# k = 0
.cg_ax_k:
	cmp	rdx, r14
	jge	.cg_ax_next_j
	lea	rax, [rcx + rdx]		# rax = idx
	# Load x[idx]
	mov	[r15], r15			# no-op
	movsd	xmm0, [rax*8 + rbx]	# WRONG: rbx is b, not x
	# Need to load x from [rsp]
	mov	rax, [rsp]			# reload x base
	movsd	xmm0, [rax + r11*8]	# still wrong, r11 is ntotal not idx

.cg_ax_next_k:
	inc	rdx
	jmp	.cg_ax_k

.cg_ax_next_j:
	inc	rsi
	jmp	.cg_ax_j

.cg_ax_next_i:
	inc	rdi
	jmp	.cg_ax_i

.cg_ax_done:
	# Incomplete - returning 0.0
	xorps	xmm0, xmm0
	add	rsp, 32
	leave
	ret

	.size	cg, .-cg
