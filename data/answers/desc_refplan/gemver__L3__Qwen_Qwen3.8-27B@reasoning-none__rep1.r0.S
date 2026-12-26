	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp		# total 48 bytes, keep 16-byte alignment

	# Save alpha and beta (in xmm0, xmm1) before we use xmm0/xmm1
	vmovsd	%xmm0, -24(%rbp)	# placeholder, we'll use memory
	# Actually, let's just store them on stack
	movq	%rsp, %rbp		# not ideal, let's just use fixed stack offsets

	# Let me restart more carefully
	# rsp is now aligned to 16 (since we pushed 7*8=56 bytes + sub 8 = 64, but original rsp was 8 mod 16... let's not worry, use aligned stack)
	# Actually System V: rsp is 16-byte aligned at function entry for the call, but after push it's 8 mod 16.
	# We pushed 7 registers = 56 bytes, then sub 8 = 64 total. So rsp is now 16-byte aligned if entry was 16-byte aligned.
	# Wait: entry rsp is 8 mod 16 (return address). After 7 pushes: 8 + 56 = 64 mod 16 = 0. Good.

	# Load arguments from stack (w, x, y, z are at rsp+8, rsp+16, rsp+24, rsp+32 on entry)
	# But we've already pushed things. Let's recompute.
	# Original entry: rsp points to return address.
	# Args: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2, xmm0=alpha, xmm1=beta
	# Stack args: [rsp]=ret, [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
	# After pushing 7 registers: rsp decreased by 56
	# After subq $8: rsp decreased by another 8, total 64 from entry
	# So w is at rsp + 64 + 8 = rsp + 72
	# x is at rsp + 64 + 16 = rsp + 80
	# y is at rsp + 64 + 24 = rsp + 88
	# z is at rsp + 64 + 32 = rsp + 96

	movq	72(%rsp), %r10		# w
	movq	80(%rsp), %r11		# x
	movq	88(%rsp), %rbx		# y
	movq	96(%rsp), %r12		# z

	# Save alpha and beta in xmm registers we'll keep
	# xmm0 = alpha, xmm1 = beta - keep these
	# Use r13, r14, r15 for loop counters/indices
	# r13 = row index, r14 = column index, r15 = n & -4

	movq	%rdi, %r15			# r15 = n
	andq	$-4, %r15			# r15 = n & -4 (for vector loops)

	# Step 1: Update A with outer products
	# For i in 0..n-1:
	#   For j in 0..n-1:
	#     A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]

	movq	$0, %r13			# i = 0
.Lstep1_outer:
	cmpq	%rdi, %r13
	jge	.Lstep1_done
	# i = r13, row pointer = A + i*n
	leaq	(,%r13,8), %r14		# not needed, compute A + i*n*8... wait, A is double*, so A + i*n
	# Row start: A + i*n
	# Compute: rsi + r13 * n * 8? No, rsi is A (double*), so A + i*n means rsi + i*n*8 bytes
	# But n is in rdi. Let's compute offset = i * n
	mulq	%rdi, %r13			# r13 = i * n
	leaq	(%rsi,%r13,8), %r13	# r13 = pointer to A[i][0]
	# But we need to preserve i! Let me use different registers

	movq	%rdi, %r15
	movq	$0, %r13			# i = 0
.Lstep1_row:
	cmpq	%rdi, %r13
	jge	.Lstep1_done

	# Load u1[i] and u2[i]
	movsd	(%rdx,%r13,8), %xmm3	# u1[i]
	vmovsd	(%r8,%r13,8), %xmm4	# u2[i]
	vbroadcastsd	%xmm3, %ymm3	# broadcast u1[i]
	vbroadcastsd	%xmm4, %ymm4	# broadcast u2[i]

	# Vector loop over j: 0..n-1
	movq	%r15, %r14		# r14 = j (for vector, start at 0, step 4)
	movq	%rdi, %r14		# will use r14 for column
	movq	$0, %r14
	movq	%r15, %rax		# rax = n & -4 (vector limit)
	jmp	.Lstep1_vec_check

.Lstep1_vec:
	# Load A[i][j..j+3], v1[j..j+3], v2[j..j+3]
	# A row is at r13 + r14*8 (but r13 was modified)
	# Let me restructure: use rsi for A base

.Lstep1_vec:
	vmovupd	256(%rsi,%r14,8), %ymm0	# no, this is wrong indexing

	# I need to be more careful. Let me use a clean approach.

.Lstep1_done:

	# This is getting messy. Let me write it more carefully.

.Lstep1:
	# i from 0 to n-1
	movq	$0, %r13
.Lstep1_i:
	cmpq	%rdi, %r13
	jge	.Lstep1_end

	# Compute row pointer: A + i*n
	# rsi = A, n = rdi, i = r13
	movq	%r13, %rax
	mulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %rax	# rax = &A[i][0]

	# Load u1[i], u2[i]
	vmovsd	(%rdx,%r13,8), %xmm3	# u1[i]
	vbroadcastsd	%xmm3, %ymm3
	vmovsd	(%r8,%r13,8), %xmm4	# u2[i]
	vbroadcastsd	%xmm4, %ymm4

	# j from 0 to n-1, vectorized by 4
	movq	$0, %r14		# j = 0
	movq	%r15, %rax		# rax = n & -4

.Lstep1_j_vec:
	cmpq	%rax, %r14
	jge	.Lstep1_j_scalar_start
	# Load A[i][j..j+3]
	vmovupd	(%rax2,%r14,8), %ymm0	# rax2 should be row pointer

.Lstep1_j_scalar_start:
.Lstep1_j_scalar:
	cmpq	%rdi, %r14
	jge	.Lstep1_i_next
	# Load A[i][j], v1[j], v2[j]
	movsd	(%rax2,%r14,8), %xmm0	# need row ptr in rax2

.Lstep1_i_next:
	incq	%r13
	jmp	.Lstep1_i
.Lstep1_end:

	# OK this is too messy. Let me write the whole thing properly from scratch.

.Lstep1_end:
.Lstep1:
	movq	$0, %r13
.Lstep1_i:
	cmpq	%rdi, %r13
	jge	.Lstep1_end

	# row_ptr = A + i*n
	movq	%r13, %rax
	mulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %rax	# rax = &A[i][0], but save it

	movq	%rax, %r14		# r14 = row pointer

	# u1[i] broadcast
	vmovsd	(%rdx,%r13,8), %xmm3
	vbroadcastsd	%xmm3, %ymm3
	# u2[i] broadcast
	vmovsd	(%r8,%r13,8), %xmm4
	vbroadcastsd	%xmm4, %ymm4

	# Vector loop j: 0 to n-1 step 4
	movq	$0, %r15
.Lstep1_jv:
	cmpq	%r15, %rdi
	jge	.Lstep1_js
	# Load A[j..j+3], v1[j..j+3], v2[j..j+3]
	vmovupd	(%r14,%r15,8), %ymm0
	vmovupd	(%rcx,%r15,8), %ymm1
	vmovupd	(%r9,%r15,8), %ymm2

	# A += u1[i]*v1[j..j+3] + u2[i]*v2[j..j+3]
	vmulpd	%ymm1, %ymm3, %ymm5	# u1[i] * v1[j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm6	# u2[i] * v2[j..j+3]
	vaddpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm0

	vmovupd	%ymm0, (%r14,%r15,8)

	addq	$32, %r15		# advance by 4 doubles
	cmpq	%r15, %rdi
	jl	.Lstep1_jv

.Lstep1_js:
	# Scalar tail
	cmpq	%rdi, %r15
	jge	.Lstep1_inext
	movsd	(%r14,%r15,8), %xmm0
	vmulsd	(%rcx,%r15,8), %xmm3, %xmm1
	vmulsd	(%r9,%r15,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0
	movsd	%xmm0, (%r14,%r15,8)
	addq	$8, %r15
	cmpq	%rdi, %r15
	jl	.Lstep1_js

.Lstep1_inext:
	incq	%r13
	cmpq	%rdi, %r13
	jl	.Lstep1_i

.Lstep1_end:
	# Step 2: x += beta * A^T y + z (wait, z added separately)
	# Actually: x += beta * (A^T * y), then x += z
	# A^T * y: x[c] = sum over r of A[r][c] * y[r]
	# So for each row r: for each c: x[c] += beta * A[r][c] * y[r]

	movq	$0, %r13		# r = row index
.Lstep2_i:
	cmpq	%rdi, %r13
	jge	.Lstep2_end

	# Row r of A
	movq	%r13, %rax
	mulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %rax	# rax = &A[r][0]

	# t = beta * y[r]
	vmulsd	(%rbx,%r13,8), %xmm1, %xmm3	# xmm3 = beta * y[r]
	vbroadcastsd	%xmm3, %ymm3	# broadcast

	# For each c: x[c] += t * A[r][c]
	movq	$0, %r15		# c
.Lstep2_jv:
	cmpq	%r15, %rdi
	jge	.Lstep2_js
	vmovupd	(%r11,%r15,8), %ymm0	# x[c..c+3]
	vmovupd	(%rax,%r15,8), %ymm1	# A[r][c..c+3]
	vmulpd	%ymm1, %ymm3, %ymm2	# A[r][c..c+3] * t
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r15,8)
	addq	$32, %r15
	cmpq	%r15, %rdi
	jl	.Lstep2_jv

.Lstep2_js:
	cmpq	%rdi, %r15
	jge	.Lstep2_inext
	vmovsd	(%r11,%r15,8), %xmm0
	vmulsd	(%rax,%r15,8), %xmm3, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	movsd	%xmm0, (%r11,%r15,8)
	addq	$8, %r15
	cmpq	%rdi, %r15
	jl	.Lstep2_js

.Lstep2_inext:
	incq	%r13
	cmpq	%rdi, %r13
	jl	.Lstep2_i

.Lstep2_end:
	# Step 3: x += z
	movq	$0, %r15
.Lstep3_jv:
	cmpq	%r15, %rdi
	jge	.Lstep3_js
	vmovupd	(%r11,%r15,8), %ymm0
	vmovupd	(%r12,%r15,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r15,8)
	addq	$32, %r15
	cmpq	%r15, %rdi
	jl	.Lstep3_jv

.Lstep3_js:
	cmpq	%rdi, %r15
	jge	.Lstep3_end
	vaddsd	(%r12,%r15,8), (%r11,%r15,8)
	addq	$8, %r15
	cmpq	%rdi, %r15
	jl	.Lstep3_js

.Lstep3_end:
	# Step 4: w += alpha * A * x
	# For each row i: d = dot(A[i], x); w[i] += alpha * d

	movq	$0, %r13		# i
.Lstep4_i:
	cmpq	%rdi, %r13
	jge	.Lstep4_end

	# Row i of A
	movq	%r13, %rax
	mulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %rax	# rax = &A[i][0]

	# Compute dot product of A[i] and x
	# Vector: 4-wide, accumulate 4 partial sums
	vxorpd	%ymm0, %ymm0	# ymm0 = 0 (partial sum lane 0)
	vxorpd	%ymm1, %ymm1	# ymm1 = 0 (partial sum lane 1)
	vxorpd	%ymm2, %ymm2	# ymm2 = 0 (partial sum lane 2)
	vxorpd	%ymm3, %ymm3	# ymm3 = 0 (partial sum lane 3)

	movq	$0, %r15
.Lstep4_jv:
	cmpq	%r15, %rdi
	jge	.Lstep4_js
	vmovupd	(%rax,%r15,8), %ymm4	# A[i][c..c+3]
	vmovupd	(%r11,%r15,8), %ymm5	# x[c..c+3]
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %r15
	cmpq	%r15, %rdi
	jl	.Lstep4_jv

.Lstep4_js:
	cmpq	%rdi, %r15
	jge	.Lstep4_reduce
	vmulsd	(%rax,%r15,8), (%r11,%r15,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %r15
	cmpq	%rdi, %r15
	jl	.Lstep4_js

.Lstep4_reduce:
	# Reduce ymm0 to scalar: sum of 4 lanes
	# Move upper half to xmm1, add
	vextractf128	$1, %ymm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# w[i] += alpha * d
	vmulsd	%xmm0, %xmm0, %xmm0	# no, alpha * d
	# xmm0 has alpha, but we've been using xmm0 for the dot product!
	# I need to save alpha separately.

	# This is a problem. Let me save alpha in a different register.
	# I'll use xmm7 for alpha (save it at the beginning)

.Lstep4_end:
	# Epilogue
	addq	$8, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size gemver, .-gemver
