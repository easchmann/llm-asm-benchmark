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

	# Compute n & -4
	movq %rdi, %rax
	andq $-4, %rax

	# Save alpha and beta on stack to avoid clobbering
	subq $32, %rsp
	movsd %xmm0, 16(%rsp)      # alpha
	movsd %xmm1, 24(%rsp)     # beta

	movq $0, %r11             # i = 0

.Lrow_loop:
	cmpq %r10, %r11
	jge .Lrow_loop_end

	# Initialize accumulators
	vxorps %ymm2, %ymm2, %ymm2   # ymm2 = 0 (A accumulator)
	vxorps %ymm3, %ymm3, %ymm3   # ymm3 = 0 (B accumulator)

	# Vector part: process 4 doubles at a time
	movq %rax, %r12          # r12 = number of elements to process (n & -4)
	movq $0, %r13            # r13 = column index j for vector loop
	jmp .Lvec_loop_check

.Lvec_loop_check:
	cmpq %rax, %r13
	jge .Lvec_loop_end

	# Load x[j..j+3]
	vmovups (%r8,%r13,8), %ymm4   # ymm4 = x[j..j+3]

	# Load A row[j..j+3] and multiply-add
	vmulps (%rsi,%r13,8), %ymm4, %ymm5   # ymm5 = A[i][j..j+3] * x[j..j+3]
	vaddps %ymm5, %ymm2, %ymm2           # ymm2 += ymm5

	# Load B row[j..j+3] and multiply-add
	vmulps (%rdx,%r13,8), %ymm4, %ymm5   # ymm5 = B[i][j..j+3] * x[j..j+3]
	vaddps %ymm5, %ymm3, %ymm3           # ymm3 += ymm5

	addq $4, %r13
	jmp .Lvec_loop_check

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
	movq %rax, %r13          # r13 = start of tail
	cmpq %r10, %r13
	jge .Ltail_done

.Ltail_loop:
	cmpq %r10, %r13
	jge .Ltail_done

	movsd (%rsi,%r13,8), %xmm4    # A[i][j]
	mulsd (%r8,%r13,8), %xmm4     # * x[j]
	addsd %xmm4, %xmm2            # add to A sum

	movsd (%rdx,%r13,8), %xmm4    # B[i][j]
	mulsd (%r8,%r13,8), %xmm4     # * x[j]
	addsd %xmm4, %xmm3            # add to B sum

	addq $1, %r13
	jmp .Ltail_loop

.Ltail_done:
	# Store results
	movsd %xmm2, (%rcx,%r11,8)    # tmp[i] = A sum

	# y[i] = alpha * A_sum + beta * B_sum
	movsd 16(%rsp), %xmm4           # alpha
	mulsd %xmm2, %xmm4             # alpha * A_sum
	movsd 24(%rsp), %xmm5           # beta
	mulsd %xmm3, %xmm5             # beta * B_sum
	addsd %xmm5, %xmm4             # alpha*A + beta*B
	movsd %xmm4, (%r9,%r11,8)      # y[i]

	# Advance row pointers by 8*n bytes
	movq %r10, %r12
	shlq $3, %r12                 # r12 = 8*n
	addq %r12, %rsi               # rsi += 8*n
	addq %r12, %rdx               # rdx += 8*n

	addq $1, %r11                 # i++
	jmp .Lrow_loop

.Lrow_loop_end:
	vzeroupper
	addq $32, %rsp
	ret

	.size gesummv, .-gesummv
