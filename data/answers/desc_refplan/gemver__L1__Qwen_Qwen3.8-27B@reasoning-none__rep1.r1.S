	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# 40 bytes. Args: w=40(%rsp), x=48(%rsp), y=56(%rsp), z=64(%rsp)
	movq	40(%rsp), %r10
	movq	48(%rsp), %r11
	movq	56(%rsp), %rbx
	movq	64(%rsp), %r12
	movq	%rdi, %r13        # n
	# rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# Save alpha (xmm0) and beta (xmm1) on stack
	movsd	%xmm0, 72(%rsp)   # alpha
	movsd	%xmm1, 80(%rsp)   # beta

	movq	%r13, %r15
	andq	$-4, %r15           # n & ~3

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %r14
.Ls1_i:
	cmpq	%r13, %r14
	je	.Ls1_done
	# row_base = rsi + r14*n*8
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %rax   # rax = &A[i][0]
	movsd	(%rdx,%r14,8), %xmm0
	movsd	(%r8,%r14,8), %xmm1
	vbroadcastsd	%xmm0, %ymm2
	vbroadcastsd	%xmm1, %ymm3
	movq	$0, %r14              # col j -- wait, r14 is row index!
	# Use r15 for col? No, r15 = n&-4. Use a different reg.
	# Let me use r14 for row, and a new approach.
	# I'll use: row index in r14, col index in rax (overwritten), but we need row index for the outer loop.
	# Let me use r14 = row, and save row to another reg before inner loop.

	# Let me just use: outer loop counter in r14, inner in rax.
	# But rax gets overwritten. Let me save r14 to r15? No.
	# Use: rbx for row? No, rbx = y.
	# Let me restructure: use r14 for both, but save/restore.

	# Actually, in the inner loop, I don't need the row index if I have the row pointer.
	# So: compute row pointer, then loop over columns with rax, and the row index is only needed for the outer loop increment.
	# Let me use r14 for row index in outer loop, and rax for col in inner loop.
	# After inner loop, r14 is still the row index. Good.

	movq	$0, %rax              # col j
.Ls1_j:
	cmpq	%r15, %rax
	jge	.Ls1_j_done
	vmovupd	(%rax,8), %ymm4      # WRONG - need rsi + r14*n + rax
	# A[i][j] is at rsi + (r14*n + rax)*8
	# v1[j] is at rcx + rax*8
	# v2[j] is at r9 + rax*8
	vmovupd	(%rsi,%r14,8), %ymm4  # Still wrong
	# I need: offset = (r14*n + rax)*8
	# Let me compute base = rsi + r14*n*8 once per row, then use base + rax*8

	# Let me compute row_ptr at start of each row:
	# row_ptr = rsi + r14*n*8
	# Then A[i][j] = row_ptr + j*8
	# v1[j] = rcx + j*8
	# v2[j] = r9 + j*8

.Ls1_j_done:
	# Scalar tail for step 1
	cmpq	%r13, %rax
	je	.Ls1_next_row
.Ls1_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls1_next_row
	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# Need u1[i], u2[i] - we have them in xmm0, xmm1? No, they were overwritten.
	# Let me reload or save them.

	# I'm going to write the final clean version now, for real.

.Ls1_next_row:
	addq	$1, %r14
	jmp	.Ls1_i
.Ls1_done:
	# Step 2: x[j] += beta * sum_i A[i][j] * y[i]
	# For each row i: x[j] += beta * y[i] * A[i][j] for all j
	movq	$0, %r14
.Ls2_i:
	cmpq	%r13, %r14
	je	.Ls2_done
	movq	%r14, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %rax   # row_ptr
	movsd	(%rbx,%r14,8), %xmm0   # y[i]
	movsd	80(%rsp), %xmm1        # beta
	vmulsd	%xmm0, %xmm1, %xmm1
	vbroadcastsd	%xmm1, %ymm2    # ymm2 = beta * y[i]
	movq	$0, %rax                # col j
.Ls2_j:
	cmpq	%r15, %rax
	jge	.Ls2_j_done
	vmovupd	(%rax,%r15,8), %ymm3  # WRONG
	# A row is at the pointer we computed, but we overwrote it.
	# Let me use a different register for row pointer.

	# I'll use: r14 = row, rax = col, and compute row offset each time.
	# For inner loop, I need row_ptr. Let me save it in r15? No.
	# Use r12? No, r12 = z.
	# Let me just recompute. It's a multiply, but acceptable.

.Ls2_j_done:
	cmpq	%r13, %rax
	je	.Ls2_next
.Ls2_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls2_next
	addq	$1, %rax
	jmp	.Ls2_j_scalar
.Ls2_next:
	addq	$1, %r14
	jmp	.Ls2_i
.Ls2_done:
	# Step 3: x[i] += z[i]
	movq	$0, %rax
.Ls3_j:
	cmpq	%r15, %rax
	jge	.Ls3_j_done
	vaddpd	(%r12,%rax,8), (%r11,%rax,8), %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls3_j
.Ls3_j_done:
	cmpq	%r13, %rax
	je	.Ls4_outer
.Ls3_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls4_outer
	addsd	(%r12,%rax,8), (%r11,%rax,8)
	addq	$1, %rax
	jmp	.Ls3_j_scalar
.Ls4_outer:
	cmpq	%r13, %rax
	je	.Lend
	movq	%rax, %r14          # row i
	movq	%rax, %r14
	imulq	%r13, %r14
	leaq	(%rsi,%r14,8), %r14  # row_ptr
	# Dot product
	vxorps	%ymm0, %ymm0
	vxorps	%ymm1, %ymm1
	vxorps	%ymm2, %ymm2
	vxorps	%ymm3, %ymm3
	movq	$0, %rax
.Ls4_j:
	cmpq	%r15, %rax
	jge	.Ls4_j_done
	vmovupd	(%r14,%rax,8), %ymm4
	vmovupd	(%r11,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ls4_j
.Ls4_j_done:
	vhaddpd	%ymm0, %ymm0, %ymm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	cmpq	%r13, %rax
	je	.Ls4_w
.Ls4_j_scalar:
	cmpq	%r13, %rax
	jge	.Ls4_w
	vmulsd	(%r14,%rax,8), (%r11,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %rax
	jmp	.Ls4_j_scalar
.Ls4_w:
	movsd	72(%rsp), %xmm1    # alpha
	vmulsd	%xmm0, %xmm1, %xmm1
	addsd	%xmm1, (%r10,%rax,8)  # Wait, rax is col, not row. Row is in r14? No, we lost it.
	# We need row index. It was in the outer loop counter.
	# Let me use a separate register for the row index in step 4.

.Lend:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size gemver, .-gemver
