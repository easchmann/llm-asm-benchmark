	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x, const double *y,
#             const double *z)
#
# System V x86-64 calling convention:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rcx  = A
#   r8   = u1
#   r9   = v1
#   [rsp+8]  = u2
#   [rsp+16] = v2
#   [rsp+24] = w
#   [rsp+32] = x
#   [rsp+40] = y
#   [rsp+48] = z

gemver:
	push	rbp
	mov	rbp, rsp

	# Allocate stack frame
	sub	rsp, 256

	# Save callee-saved GPRs
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Save callee-saved SSE registers (xmm6-xmm15)
	movapd	[rsp+0],   xmm6
	movapd	[rsp+16],  xmm7
	movapd	[rsp+32],  xmm8
	movapd	[rsp+48],  xmm9
	movapd	[rsp+64],  xmm10
	movapd	[rsp+80],  xmm11
	movapd	[rsp+96],  xmm12
	movapd	[rsp+112], xmm13
	movapd	[rsp+128], xmm14
	movapd	[rsp+144], xmm15

	# Load stack parameters
	# After pushes, rsp has moved. The original caller's rsp is at rbp.
	# Stack args are at rbp+8, rbp+16, rbp+24, rbp+32, rbp+40, rbp+48
	mov	r12, [rbp+8]    # u2
	mov	r13, [rbp+16]   # v2
	mov	r14, [rbp+24]   # w
	mov	r15, [rbp+32]   # x
	mov	r10, [rbp+40]   # y
	mov	r11, [rbp+48]   # z

	# Now:
	# rdi  = n
	# xmm0 = alpha
	# xmm1 = beta
	# rcx  = A
	# r8   = u1
	# r9   = v1
	# r12  = u2
	# r13  = v2
	# r14  = w
	# r15  = x
	# r10  = y
	# r11  = z

	mov	rbx, rdi          # rbx = n

	# Save alpha and beta to stack
	movapd	[rsp+160], xmm0   # save alpha
	movapd	[rsp+176], xmm1   # save beta

	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	mov	r10, 0            # i = 0
.L1_loop_i:
	cmp	r10, rbx
	je	.L1_done_i

	# Load u1[i] and u2[i]
	mov	r11, r10
	shl	r11, 3
	add	r11, r8
	movsd	xmm2, [r11]     # xmm2 = u1[i]

	mov	r11, r10
	shl	r11, 3
	add	r11, r12
	movsd	xmm3, [r11]     # xmm3 = u2[i]

	# Inner loop over j
	mov	r11, 0            # j = 0
.L1_loop_j:
	cmp	r11, rbx
	je	.L1_done_j

	# Load v1[j] and v2[j]
	mov	r12, r11
	shl	r12, 3
	add	r12, r9
	movsd	xmm4, [r12]     # xmm4 = v1[j]

	mov	r12, r11
	shl	r12, 3
	add	r12, r13
	movsd	xmm5, [r12]     # xmm5 = v2[j]

	# Compute product sum
	mulsd	xmm4, xmm2      # xmm4 = u1[i] * v1[j]
	mulsd	xmm5, xmm3      # xmm5 = u2[i] * v2[j]
	addsd	xmm4, xmm5      # xmm4 = sum

	# Add to A[i][j]
	mov	r12, r10
	mov	r13, rbx
	imul	r12, r13         # r12 = i * n
	add	r12, r11          # r12 = i*n + j
	shl	r12, 3
	add	r12, rcx
	addsd	[r12], xmm4

	incl	r11
	jmp	.L1_loop_j
.L1_done_j:

	incl	r10
	jmp	.L1_loop_i
.L1_done_i:

	# Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
	mov	r10, 0            # i = 0
.L2_loop_i:
	cmp	r10, rbx
	je	.L2_done_i

	# Compute sum = 0
	pxor	xmm2, xmm2      # xmm2 = accumulator

	mov	r11, 0            # j = 0
.L2_loop_j:
	cmp	r11, rbx
	je	.L2_done_j

	# A[j][i] is at A + (j*n + i)*8
	mov	r12, r11
	mov	r13, rbx
	imul	r12, r13         # r12 = j * n
	add	r12, r10          # r12 = j*n + i
	shl	r12, 3
	add	r12, rcx
	movsd	xmm3, [r12]     # xmm3 = A[j][i]

	# y[j]
	mov	r12, r11
	shl	r12, 3
	add	r12, r10          # r12 = y + j*8
	movsd	xmm4, [r12]     # xmm4 = y[j]

	mulsd	xmm3, xmm4      # xmm3 = A[j][i] * y[j]
	addsd	xmm2, xmm3      # xmm2 += xmm3

	incl	r11
	jmp	.L2_loop_j
.L2_done_j:

	# x[i] += beta * sum
	movsd	xmm3, [rsp+176] # xmm3 = beta
	mulsd	xmm2, xmm3      # xmm2 = beta * sum

	# x[i]
	mov	r11, r10
	shl	r11, 3
	add	r11, r15
	addsd	[r11], xmm2

	incl	r10
	jmp	.L2_loop_i
.L2_done_i:

	# Phase 3: x[i] += z[i]
	mov	r10, 0
.L3_loop_i:
	cmp	r10, rbx
	je	.L3_done_i

	mov	r12, r10
	shl	r12, 3            # r12 = i * 8

	# Load z[i]
	add	r12, r11          # r12 = z + i*8
	movsd	xmm2, [r12]     # xmm2 = z[i]

	# Add to x[i]
	mov	r13, r10
	shl	r13, 3
	add	r13, r15          # r13 = x + i*8
	addsd	[r13], xmm2

	incl	r10
	jmp	.L3_loop_i
.L3_done_i:

	# Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
	movapd	xmm2, [rsp+160]  # xmm2 = alpha

	mov	r10, 0            # i = 0
.L4_loop_i:
	cmp	r10, rbx
	je	.L4_done_i

	# Compute sum = 0
	pxor	xmm3, xmm3

	mov	r11, 0            # j = 0
.L4_loop_j:
	cmp	r11, rbx
	je	.L4_done_j

	# A[i][j] is at A + (i*n + j)*8
	mov	r12, r10
	mov	r13, rbx
	imul	r12, r13         # r12 = i*n
	add	r12, r11          # r12 = i*n + j
	shl	r12, 3
	add	r12, rcx
	movsd	xmm4, [r12]     # xmm4 = A[i][j]

	# x[j]
	mov	r12, r11
	shl	r12, 3
	add	r12, r15
	movsd	xmm5, [r12]     # xmm5 = x[j]

	mulsd	xmm4, xmm5      # xmm4 = A[i][j] * x[j]
	addsd	xmm3, xmm4      # xmm3 += xmm4

	incl	r11
	jmp	.L4_loop_j
.L4_done_j:

	# w[i] += alpha * sum
	mulsd	xmm3, xmm2      # xmm3 = alpha * sum

	# w[i]
	mov	r12, r10
	shl	r12, 3
	add	r12, r14
	addsd	[r12], xmm3

	incl	r10
	jmp	.L4_loop_i
.L4_done_i:

	# Restore SSE registers
	movapd	xmm6,  [rsp+0]
	movapd	xmm7,  [rsp+16]
	movapd	xmm8,  [rsp+32]
	movapd	xmm9,  [rsp+48]
	movapd	xmm10, [rsp+64]
	movapd	xmm11, [rsp+80]
	movapd	xmm12, [rsp+96]
	movapd	xmm13, [rsp+112]
	movapd	xmm14, [rsp+128]
	movapd	xmm15, [rsp+144]

	# Restore GPRs
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx

	leave
	ret

	.size gemver, .-gemver
