	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V):
	# rdi = n
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8  = x
	# r9  = y
	# xmm0 = alpha
	# xmm1 = beta

	# Save n
	movq %rdi, %r10

	# Compute n & -4 (number of elements we can process with 256-bit vectors, 4 at a time)
	movq %rdi, %r14
	andq $-4, %r14

	# Compute 8*n for row stride
	movq %rdi, %r15
	shlq $3, %r15

	# Save alpha and beta in YMM registers to keep them around
	# We'll use ymm0 for alpha and ymm1 for beta throughout
	# (xmm0 and xmm1 arrive in the lower 128 bits, upper 128 bits are undefined but we only use lower 64 bits)
	vmovaps %xmm0, %xmm0    # ensure lower 64 bits of xmm0 = alpha; actually just keep as is
	# Actually, let's just use xmm0 and xmm1 directly since they hold alpha and beta
	# But we need to be careful: vextractf128 etc. may clobber. Let's save them in ymm registers we won't touch.
	# Use ymm6 for alpha (lower double) and ymm7 for beta (lower double)
	vmovsd %xmm0, %xmm6     # xmm6[0] = alpha
	vmovsd %xmm1, %xmm7     # xmm7[0] = beta

	movq $0, %r11           # i = 0

.Lrow_loop:
	cmpq %r10, %r11
	jge .Lrow_loop_end

	# Initialize accumulators
	vxorps %ymm2, %ymm2, %ymm2   # ymm2 = 0 (A accumulator)
	vxorps %ymm3, %ymm3, %ymm3   # ymm3 = 0 (B accumulator)

	# Vector part: process 4 doubles at a time
	movq %r14, %r12          # r12 = number of elements to process (n & -4)
	movq $0, %r13            # r13 = column index j for vector loop

	cmpq %r12, %r13
	jge .Lvec_loop_end

.Lvec_loop:
	# Load x[j..j+3]
	vmovups (%r8,%r13,8), %ymm4   # ymm4 = x[j..j+3]

	# Load A row[j..j+3] and multiply-add
	vmulps (%rsi,%r13,8), %ymm4, %ymm5   # ymm5 = A[i][j..j+3] * x[j..j+3]
	vaddps %ymm5, %ymm2, %ymm2           # ymm2 += ymm5

	# Load B row[j..j+3] and multiply-add
	vmulps (%rdx,%r13,8), %ymm4, %ymm5   # ymm5 = B[i][j..j+3] * x[j..j+3]
	vaddps %ymm5, %ymm3, %ymm3           # ymm3 += ymm5

	addq $4, %r13
	cmpq %r12, %r13
	jl .Lvec_loop

.Lvec_loop_end:
	# Reduce ymm2 to scalar (sum of 4 doubles)
	vpermilps $0x31, %ymm2, %ymm5  # ymm5 = [e1, e0, e3, e2]
	vaddps %ymm2, %ymm5, %ymm2     # ymm2 = [e0+e1, e1+e0, e2+e3, e3+e2]
	vextractf128 $1, %ymm2, %xmm5  # xmm5 = upper 128 bits
	vaddpd %xmm5, %xmm2, %xmm2     # xmm2 = [s0+s2, s1+s3]
	vpermilpd $1, %xmm2, %xmm5     # swap the two doubles
	vaddpd %xmm5, %xmm2, %xmm2     # xmm2[0] = total sum

	# Reduce ymm3 to scalar
	vpermilps $0x31, %ymm3, %ymm5  # ymm5 = [e1, e0, e3, e2]
	vaddps %ymm3, %ymm5, %ymm3     # ymm3 = [e0+e1, e1+e0, e2+e3, e3+e2]
	vextractf128 $1, %ymm3, %xmm5  # xmm5 = upper 128 bits
	vaddpd %xmm5, %xmm3, %xmm3     # xmm3 = [s0+s2, s1+s3]
	vpermilpd $1, %xmm3, %xmm5     # swap the two doubles
	vaddpd %xmm5, %xmm3, %xmm3     # xmm3[0] = total sum

	# Scalar tail: process remaining elements from (n & -4) to n-1
	cmpq %r10, %r12
	jge .Ltail_done

.Ltail_loop:
	cmpq %r10, %r12
	jge .Ltail_done

	movsd (%rsi,%r12,8), %xmm4    # A[i][j]
	mulsd (%r8,%r12,8), %xmm4     # * x[j]
	addsd %xmm4, %xmm2            # add to A sum

	movsd (%rdx,%r12,8), %xmm4    # B[i][j]
	mulsd (%r8,%r12,8), %xmm4     # * x[j]
	addsd %xmm4, %xmm3            # add to B sum

	addq $1, %r12
	jmp .Ltail_loop

.Ltail_done:
	# Store results
	movsd %xmm2, (%rcx,%r11,8)    # tmp[i] = A sum

	# y[i] = alpha * A_sum + beta * B_sum
	# xmm6[0] = alpha, xmm7[0] = beta
	mulsd %xmm2, %xmm6            # xmm6 = alpha * A_sum
	mulsd %xmm3, %xmm7            # xmm7 = beta * B_sum
	addsd %xmm7, %xmm6            # xmm6 = alpha*A + beta*B
	movsd %xmm6, (%r9,%r11,8)     # y[i]

	# Advance row pointers by 8*n bytes
	addq %r15, %rsi               # rsi += 8*n
	addq %r15, %rdx               # rdx += 8*n

	addq $1, %r11                 # i++
	jmp .Lrow_loop

.Lrow_loop_end:
	vzeroupper
	ret

	.size gesummv, .-gesummv
