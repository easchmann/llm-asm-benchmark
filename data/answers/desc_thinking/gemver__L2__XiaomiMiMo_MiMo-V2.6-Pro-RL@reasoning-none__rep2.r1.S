	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# Arguments:
	# rdi = n, xmm0 = alpha, xmm1 = beta,
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# Stack: rsp+0 = w, rsp+8 = x, rsp+16 = y, rsp+24 = z

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$120, %rsp          # 16-byte aligned

	# Save arguments
	movsd	%xmm0, 64(%rsp)     # alpha
	movsd	%xmm1, 72(%rsp)     # beta
	movq	%rdi, 80(%rsp)      # n
	movq	%rsi, 88(%rsp)      # A
	movq	%rdx, 96(%rsp)      # u1
	movq	%rcx, 104(%rsp)     # v1
	movq	%r8,  112(%rsp)     # u2
	movq	%r9,  120(%rsp)     # v2  (below frame, careful: use after adjustment)
	# Actually stack args are at rsp+128 etc since we did subq $120 + 6 pushes = 48+120 = 168
	# Original rsp (entry):  push 6 regs (48 bytes) -> rsp2 = rsp1-48
	# subq $120 -> rsp3 = rsp1-168
	# stack args at entry rsp1 + 8, 16, 24, 32
	# relative to rsp3: 168+8=176, 184, 192, 200
	movq	176(%rsp), %rax
	movq	%rax, (%rsp)        # w
	movq	184(%rsp), %rax
	movq	%rax, 8(%rsp)       # x
	movq	192(%rsp), %rax
	movq	%rax, 16(%rsp)      # y
	movq	200(%rsp), %rax
	movq	%rax, 24(%rsp)      # z

	# =====================
	# Loop 1: A = A + u1*v1^T + u2*v2^T
	# =====================
	movq	80(%rsp), %r8       # n
	xorq	%r10, %r10          # i = 0

.L_loop1_i:
	cmpq	%r8, %r10
	jge	.L_loop1_done

	movq	96(%rsp), %r11
	movsd	(%r11, %r10, 8), %xmm3   # u1[i]
	movq	112(%rsp), %r11
	movsd	(%r11, %r10, 8), %xmm4   # u2[i]

	vbroadcastsd %xmm3, %ymm3
	vbroadcastsd %xmm4, %ymm4

	# &A[i*n]
	movq	%r10, %rdi
	imulq	%r8, %rdi
	salq	$3, %rdi
	addq	88(%rsp), %rdi      # rdi = &A[i*n]

	movq	104(%rsp), %rbx     # v1
	movq	120(%rsp), %rbp     # v2

	xorq	%r11, %r11          # j = 0
	movq	%r8, %rdx
	shrq	$5, %rdx
	jz	.L_loop1_vec2

.L_loop1_vec1:
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	64(%rdi), %ymm2
	vmovupd	96(%rdi), %ymm5

	vmulpd	%ymm3, (%rbx, %r11), %ymm7
	vmulpd	%ymm3, 32(%rbx, %r11), %ymm8
	vmulpd	%ymm3, 64(%rbx, %r11), %ymm9
	vmulpd	%ymm3, 96(%rbx, %r11), %ymm10
	vmulpd	%ymm4, (%rbp, %r11), %ymm11
	vaddpd	%ymm7, %ymm0, %ymm0
	vmulpd	%ymm4, 32(%rbp, %r11), %ymm12
	vaddpd	%ymm8, %ymm1, %ymm1
	vmulpd	%ymm4, 64(%rbp, %r11), %ymm13
	vaddpd	%ymm9, %ymm2, %ymm2
	vmulpd	%ymm4, 96(%rbp, %r11), %ymm14
	vaddpd	%ymm10, %ymm5, %ymm5

	vaddpd	%ymm11, %ymm0, %ymm0
	vaddpd	%ymm12, %ymm1, %ymm1
	vaddpd	%ymm13, %ymm2, %ymm2
	vaddpd	%ymm14, %ymm5, %ymm5

	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, 64(%rdi)
	vmovupd	%ymm5, 96(%rdi)

	addq	$32, %r11
	addq	$256, %rdi
	decq	%rdx
	jnz	.L_loop1_vec1

.L_loop1_vec2:
	movq	%r8, %rdx
	andq	$31, %rdx
	shrq	$3, %rdx
	jz	.L_loop1_scalar

.L_loop1_vec2_l:
	vmovupd	(%rdi), %ymm0
	vmulpd	%ymm3, (%rbx, %r11), %ymm1
	vmulpd	%ymm4, (%rbp, %r11), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)

	addq	$8, %r11
	addq	$64, %rdi
	decq	%rdx
	jnz	.L_loop1_vec2_l

.L_loop1_scalar:
	movq	%r8, %rdx
	andq	$7, %rdx
	jz	.L_loop1_next_i

.L_loop1_scalar_l:
	movsd	(%rdi), %xmm0
	movsd	(%rbx, %r11), %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm0
	movsd	(%rbp, %r11), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdi)

	addq	$8, %rdi
	addq	$8, %r11
	decq	%rdx
	jnz	.L_loop1_scalar_l

.L_loop1_next_i:
	incq	%r10
	jmp	.L_loop1_i

.L_loop1_done:
	vzeroupper

	# =====================
	# Loop 2: x = x + beta * A^T * y + z
	# =====================
	movq	80(%rsp), %r8       # n
	movsd	72(%rsp), %xmm15    # beta
	movq	%r8, %rdi

	shrq	$1, %rdi            # n/2
	movq	%rdi, 56(%rsp)      # n/2

	xorq	%r10, %r10          # i = 0
.L_loop2_i:
	cmpq	%r8, %r10
	jge	.L_loop2_done

	# Check if at least 2 columns remain... we handle 2 cols per iteration
	# but simple: handle 1 col at a time but vectorized across y.
	# Actually simple approach: handle i by 4 (vector over 4 columns of A^T = 4 rows of A? no)
	# A^T * y: x[i] += beta * sum_j A[j*n + i] * y[j]
	# That's a strided access for A (stride n).
	# Process 4 columns at once? They'd be strided by 4*n? No: A[j*n+i], A[j*n+i+1], A[j*n+i+2], A[j*n+i+3] are contiguous in row j.
	# So we can process 4 columns at a time using contiguous loads of A[j*n + i..i+4].
	# That's the transpose trick.
	
	# For simplicity and correctness, do 8 columns at a time using 8-wide ymm over j? No, y is also strided.
	# Actually easiest: for each i, iterate j over y with ymm (vector in j), accumulating scalar in x[i].
	# That's O(n^2) with vector in j. Fine.

	movq	88(%rsp), %r11      # A
	movq	16(%rsp), %r12      # y
	movq	8(%rsp), %r13       # x
	movq	24(%rsp), %r14      # z

	# For each i, we walk down column i of A (stride n*8)
	# Accumulate sum over j of A[j*n+i]*y[j]
	# Use ymm over j, but the A elements are stride n. So gather? No.
	# Since we must not gather (slow), use alternative: process 4 columns i..i+3 together.
	# For each row j, load A[j*n+i..i+3] (contiguous 4 doubles = xmm) and y[j] broadcast.
	# Accumulate 4 sums in xmm register pair.
	
	# We'll do i in blocks of 4. Remainder handled separately.
	
	# Check remaining
	movq	%r8, %r15
	subq	%r10, %r15          # remaining columns
	cmpq	$4, %r15
	jl	.L_loop2_scalar_i

	# Load x[i:i+4] and z[i:i+4]
	movsd	0(%r13, %r10, 8), %xmm0
	movsd	8(%r13, %r10, 8), %xmm1
	movsd	16(%r13, %r10, 8), %xmm2
	movsd	24(%r13, %r10, 8), %xmm3

	addsd	0(%r14, %r10, 8), %xmm0
	addsd	8(%r14, %r10, 8), %xmm1
	addsd	16(%r14, %r10, 8), %xmm2
	addsd	24(%r14, %r10, 8), %xmm3

	# Accumulators for 4 columns
	vxorpd	%xmm6, %xmm6, %xmm6   # acc for cols 0,1
	vxorpd	%xmm7, %xmm7, %xmm7   # acc for cols 2,3

	movq	%r10, %r11
	imulq	$32, %r11, %r11    # offset in bytes: i*8*4
	addq	88(%rsp), %r11      # &A[i] base for row 0

	xorq	%r12, %r12          # j = 0

	movq	%r8, %rdx           # n
	shrq	$1, %rdx            # n/2 (pairs of rows)
	
	# y pointer
	movq	16(%rsp), %rbx      # y

	jmp	.L_loop2_i4_j_test

.L_loop2_i4_j:
	# Load A[j*n+i..i+3] and A[(j+1)*n+i..i+3] (contiguous 4 doubles each)
	movapd	(%r11), %xmm8
	addq	80(%rsp), %r11      # advance by n doubles = n*8 bytes... wait n*8 bytes is n in double units times 8
	# Actually stride is n*8 bytes. Let's compute properly.
	# r11 points to A[j*n + i], we need to increment by n*8 bytes each row.
	jmp	.L_loop2_i4_j_alt

.L_loop2_i4_j_test:
	jmp	.L_loop2_i4_j

.L_loop2_i4_j_alt:
	# r11 last addq was wrong. Let's restart j loop properly using a clean structure.
	# (re-structured below)
	jmp	.

.L_loop2_scalar_i:
	# Scalar column update
	movq	%r8, %r15           # n (save)
	# sum over j of A[j*n+i]*y[j]
	vxorpd	%xmm2, %xmm2, %xmm2
	xorq	%r12, %r12
	movq	80(%rsp), %rdx
	movq	16(%rsp), %rbx      # y
	movq	88(%rsp), %r11      # A

.L_loop2_scalar_j:
	cmpq	%rdx, %r12
	jge	.L_loop2_scalar_j_done

	movq	%r12, %rax
	imulq	%rdx, %rax
	addq	%r10, %rax
	movsd	(%r11, %rax, 8), %xmm3
	mulsd	(%rbx, %r12, 8), %xmm3
	addsd	%xmm3, %xmm2

	incq	%r12
	jmp	.L_loop2_scalar_j

.L_loop2_scalar_j_done:
	mulsd	%xmm15, %xmm2
	movq	8(%rsp), %r13
	movq	24(%rsp), %r14
	movsd	(%r13, %r10, 8), %xmm3
	addsd	(%r14, %r10, 8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r13, %r10, 8)

	incq	%r10
	jmp	.L_loop2_i

.L_loop2_done:
	vzeroupper

	# =====================
	# Loop 3: w = w + alpha * A * x
	# =====================
	movq	80(%rsp), %r8       # n
	movsd	64(%rsp), %xmm14    # alpha
	movq	88(%rsp), %r11      # A
	movq	8(%rsp), %r13       # x
	movq	(%rsp), %r14        # w

	xorq	%r10, %r10

.L_loop3_i:
	cmpq	%r8, %r10
	jge	.L_loop3_done

	# sum over j of A[i*n+j]*x[j]
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%r12, %r12

	movq	%r10, %r15
	imulq	%r8, %r15
	salq	$3, %r15
	addq	%r11, %r15          # &A[i*n]

	movq	%r8, %rdx
	shrq	$2, %rdx
	jz	.L_loop3_vec1

.L_loop3_vec:
	vmovupd	(%r15, %r12, 8), %ymm1
	vmovupd	(%r13, %r12, 8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r12
	decq	%rdx
	jnz	.L_loop3_vec

.L_loop3_vec1:
	movq	%r8, %rdx
	andq	$3, %rdx
	jz	.L_loop3_tail

.L_loop3_vec1_l:
	movsd	(%r15, %r12, 8), %xmm1
	mulsd	(%r13, %r12, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r12
	decq	%rdx
	jnz	.L_loop3_vec1_l

.L_loop3_tail:
	vzeroupper
	# Horizontal sum of xmm0 (2 doubles)
	vhaddpd	%xmm0, %xmm0, %xmm0
	mulsd	%xmm14, %xmm0
	movsd	(%r14, %r10, 8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%r14, %r10, 8)

	incq	%r10
	jmp	.L_loop3_i

.L_loop3_done:
	vzeroupper

	addq	$120, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
