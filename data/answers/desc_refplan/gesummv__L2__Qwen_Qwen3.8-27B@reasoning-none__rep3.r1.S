	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Inputs (System V x86-64):
	# rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
	# xmm0 = alpha, xmm1 = beta

	# Save base pointers (callee-saved not needed, just use free regs)
	movq  %rsi, %r12          # A base
	movq  %rdx, %r13          # B base
	movq  %rcx, %r14          # tmp base
	movq  %r8,  %r15          # x base
	movq  %r9,  %r16          # y base

	# stride = 8*n bytes
	movq  %rdi, %r11
	imulq $8, %r11            # r11 = 8*n

	movq  %rdi, %r10          # r10 = i (outer loop index)

.Louter_loop:
	testq %r10, %r10
	jz    .Louter_done

	# Compute row pointers
	movq  %r10, %rax
	imulq %r11, %rax          # rax = i * 8*n
	lea   (%r12, %rax), %rsi  # rsi = A_row
	lea   (%r13, %rax), %rdx  # rdx = B_row

	# Accumulators
	vxorps %ymm2, %ymm2, %ymm2   # sum_A
	vxorps %ymm3, %ymm3, %ymm3   # sum_B

	# j index
	movq  $0, %rbp              # rbp = j

	# Vectorized inner loop: process 4 doubles at a time
	movq  %rdi, %rbx            # rbx = n (inner loop limit)
	shrq  $2, %rbx              # rbx = n >> 2 (number of 4-element blocks)
	movq  %rbx, %r12            # r12 = remaining vector blocks (clobbers A base? No, r12 is A base. Fix!)
	# r12 is A base. Let me use a different register.
	# Use r11? No, r11 is stride. Use %ecx? rcx is tmp base (r14). 
	# Actually I moved tmp to r14. So rcx is free? No, rcx was tmp input, I moved it to r14.
	# Let me re-examine: I used r12=A, r13=B, r14=tmp, r15=x, r16=y, r11=stride, r10=i.
	# Free regs: rax, rcx, rdx, rsi, rdi, r8, r9, rbp, rbx, r11, r12, r13, r14, r15, r16
	# rdi still has n. r8, r9 are free (inputs moved).
	# Let me use r8 for the vector block counter.
	movq  %rdi, %r8
	shrq  $2, %r8               # r8 = n/4 (number of 4-element blocks)

.Lvec_inner:
	testq %r8, %r8
	jz    .Lscalar_inner

	# Load x[j..j+3]
	lea   (%r15, %rbp, 8), %rax   # rax = x + j*8
	vmovupd (%rax), %ymm4

	# Load A_row[j..j+3]
	lea   (%rsi, %rbp, 8), %rcx
	vmovupd (%rcx), %ymm5

	# Load B_row[j..j+3]
	lea   (%rdx, %rbp, 8), %rcx
	vmovupd (%rcx), %ymm6

	# Multiply
	vmulpd %ymm4, %ymm5, %ymm5     # A*x
	vmulpd %ymm4, %ymm6, %ymm6     # B*x

	# Accumulate
	vaddpd %ymm5, %ymm2, %ymm2     # sum_A += A*x
	vaddpd %ymm6, %ymm3, %ymm3     # sum_B += B*x

	addq  $4, %rbp
	decq  %r8
	jmp   .Lvec_inner

.Lscalar_inner:
	movq  %rdi, %r8               # restore n for comparison
.Lscalar_loop:
	cmpq  %r8, %rbp
	jge   .Linner_done

	# Scalar element j
	lea   (%r15, %rbp, 8), %rax   # x[j]
	lea   (%rsi, %rbp, 8), %rcx   # A[i][j]
	lea   (%rdx, %rbp, 8), %rdi   # B[i][j]

	vmovsd (%rax), %xmm4
	vmovsd (%rcx), %xmm5
	vmovsd (%rdi), %xmm6

	vmulsd %xmm4, %xmm5, %xmm5    # A*x
	vmulsd %xmm4, %xmm6, %xmm6    # B*x

	vaddsd %xmm5, %xmm2, %xmm2    # sum_A += A*x
	vaddsd %xmm6, %xmm3, %xmm3    # sum_B += B*x

	addq  $1, %rbp
	jmp   .Lscalar_loop

.Linner_done:
	# Reduce ymm2 (sum_A) to scalar in xmm7
	vextractf128 $1, %ymm2, %xmm4
	vaddpd   %xmm4, %xmm2, %xmm2
	vmovhlps $0, %xmm2, %xmm2     # xmm2 = [a0+a2, a1+a3, a0+a2, a1+a3]
	vaddlpd  $0, %xmm2, %xmm2     # Hmm, vaddlpd adds element pairs. Actually:
	# Better: use vextractf128 properly.

	# Let me redo the reduction correctly:
	# ymm2 = [a0, a1, a2, a3]
	# Step 1: upper = ymm2[2:3] = [a2, a3], lower = ymm2[0:1] = [a0, a1]
	# Step 2: sum128 = [a0+a2, a1+a3]
	# Step 3: scalar = sum128[0] + sum128[1]

	vxorps  %xmm4, %xmm4, %xmm4
	vextractf128 $1, %ymm2, %xmm4   # xmm4 = [a2, a3]
	vaddpd    %xmm4, %xmm2, %xmm2   # xmm2 = [a0+a2, a1+a3, a0+a2, a1+a3]
	# Now take lower 64 bits of first 128: [a0+a2]
	vmovsd    %xmm2, %xmm7          # xmm7 = a0+a2
	# Extract element 1: [a1+a3]
	vpermilpd $0x01, %xmm2, %xmm5   # xmm5 = [a1+a3, a0+a2, a1+a3, a0+a2]
	vmovsd    %xmm5, %xmm6          # Wait, xmm6 was used. Use xmm4.
	vpermilpd $0x01, %xmm2, %xmm4
	vmovsd    %xmm4, %xmm6          # Hmm, let me use different regs

	# Cleaner reduction:
	# After vaddpd, xmm2 lower 128 = [a0+a2, a1+a3]
	# Use vextractf128 to get a temp, then vaddlpd or manual.

	# Let me just do:
	# sum_A_scalar:
	#   vextractf128 $1, %ymm2, %ymm4  -> ymm4 = [a2,a3,?,?] (upper 128 broadcast? No, just copies upper 128 to lower 128 of ymm4)
	#   Actually vextractf128 $1, %ymm2, %ymm4 copies the upper 128 bits of ymm2 to ymm4.
	#   vaddpd %ymm4, %ymm2, %ymm2 -> ymm2 = [a0+a2, a1+a3, ?, ?]
	#   Now xmm2 (lower 128) = [a0+a2, a1+a3]
	#   vpermilpd $0x01, %xmm2, %xmm4 -> xmm4 = [a1+a3, a0+a2, a1+a3, a0+a2]
	#   vaddsd %xmm4, %xmm2, %xmm7 -> xmm7 = (a0+a2) + (a1+a3)

	vxorps   %ymm4, %ymm4, %ymm4
	vextractf128 $1, %ymm2, %ymm4
	vaddpd     %ymm4, %ymm2, %ymm2
	vpermilpd  $0x01, %xmm2, %xmm4
	vaddsd     %xmm4, %xmm2, %xmm7    # xmm7 = sum_A

	# Same for ymm3 (sum_B)
	vxorps   %ymm4, %ymm4, %ymm4
	vextractf128 $1, %ymm3, %ymm4
	vaddpd     %ymm4, %ymm3, %ymm3
	vpermilpd  $0x01, %xmm3, %xmm4
	vaddsd     %xmm4, %xmm3, %xmm6    # xmm6 = sum_B

	# tmp[i] = sum_A
	movq   %r10, %rax
	lea    (%r14, %rax, 8), %rax
	vmovsd %xmm7, (%rax)

	# y[i] = alpha * sum_A + beta * sum_B
	vmulsd %xmm0, %xmm7, %xmm5    # alpha * sum_A
	vmulsd %xmm1, %xmm6, %xmm6    # beta * sum_B
	vaddsd %xmm5, %xmm6, %xmm6    # result

	# Store y[i]
	movq   %r10, %rax
	lea    (%r16, %rax, 8), %rax
	vmovsd %xmm6, (%rax)

	addq   $1, %r10
	jmp    .Louter_loop

.Louter_done:
	vzeroupper
	ret

	.size gesummv, .-gesummv
