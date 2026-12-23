	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Arguments (System V):
	# rdi = n
	# rsi = m
	# rdx = C
	# rcx = A
	# xmm0 = alpha
	# xmm1 = beta

	pushq %rbx
	movq %rsi, %rbx
	andq $-4, %rbx            # rbx = m & -4 (vector portion length)

	# Preserve alpha and beta
	movapd %xmm0, %ymm2      # ymm2 = alpha (broadcast to 4 lanes)
	vmovupd %xmm1, %ymm3     # ymm3 = beta (broadcast to 4 lanes)

	# Set up pointers
	movq %rdx, %r8           # r8 = C base
	movq %rcx, %r9           # r9 = A base
	movq %rdi, %r10          # r10 = n
	movq $0, %r11            # r11 = i = 0

.Louter:
	cmpq %r10, %r11
	jge .Ldone

	# r11 = i
	# Compute A row i pointer
	movq %r11, %r12
	imulq %rsi, %r12         # r12 = i * m
	leaq (,%r12,8), %r12     # r12 = i * m * 8
	addq %r9, %r12           # r12 = A + i*m*8 = row i of A

	# Compute C row i pointer
	movq %r11, %r13
	imulq %r10, %r13         # r13 = i * n
	leaq (,%r13,8), %r13     # r13 = i * n * 8
	addq %r8, %r13           # r13 = C + i*n*8 = row i of C

	# Inner loop: j = 0 to i
	movq $0, %r14            # r14 = j

.Linner:
	cmpq %r11, %r14
	jg .Lend_inner

	# r14 = j
	# Compute A row j pointer
	movq %r14, %r15
	imulq %rsi, %r15         # r15 = j * m
	leaq (,%r15,8), %r15     # r15 = j * m * 8
	addq %r9, %r15           # r15 = A + j*m*8 = row j of A

	# Compute dot product d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
	vxorpd %ymm4, %ymm4      # ymm4 = 0.0 (accumulator)

	movq %r12, %r16          # r16 = pointer into A row i
	movq %r15, %r17          # r17 = pointer into A row j

	# Vector loop: process 4 doubles at a time
	movq %rbx, %rax          # rax = number of elements in vector portion
	cmpq $0, %rax
	jle .Lvec_done

.Lvec_loop:
	vmovupd 0(%r16), %ymm5
	vmovupd 0(%r17), %ymm6
	vmulpd %ymm5, %ymm6, %ymm6
	vaddpd %ymm6, %ymm4, %ymm4
	addq $32, %r16
	addq $32, %r17
	subq $4, %rax
	jg .Lvec_loop

.Lvec_done:
	# Horizontal sum of ymm4
	vextractf128 $1, %ymm4, %xmm7
	vaddpd %xmm7, %ymm4, %ymm4
	# Now ymm4 has two valid doubles in the low 128 bits
	# Move upper 64 bits to xmm6
	vpermilpd $0x5, %ymm4, %ymm7   # swap: ymm7[0]=ymm4[1], ymm7[1]=ymm4[0]
	vextractf128 $1, %ymm7, %xmm6  # xmm6 = original ymm4[1]
	# Add them
	vaddsd %xmm6, %xmm4, %xmm4     # xmm4 = d

	# Scalar tail
	movq %rsi, %rax
	subq %rbx, %rax                # rax = m - (m & -4) = scalar count
	cmpq $0, %rax
	jle .Lscalar_done

.Lscalar_loop:
	vmovsd (%r16), %xmm5
	vmovsd (%r17), %xmm6
	vmulpd %xmm5, %xmm6, %xmm6
	vaddpd %xmm6, %xmm4, %xmm4
	addq $8, %r16
	addq $8, %r17
	decq %rax
	jg .Lscalar_loop

.Lscalar_done:
	# xmm4 = d (in low 64 bits)
	# C[i][j] = beta * C[i][j] + alpha * d
	# C[i][j] is at r13 + j*8
	leaq (%r13,%r14,8), %r18       # r18 = &C[i][j]

	vmovsd 0(%r18), %xmm5
	vmulsd %xmm1, %xmm5, %xmm5     # xmm5 = beta * C[i][j]  (wait, beta was in xmm1 originally, but we saved to ymm3)
	# Actually, let's use the broadcast values
	# ymm3 has beta in all 4 lanes, ymm2 has alpha in all 4 lanes
	# Let's use the scalar version from the saved broadcasts
	# For the low scalar:
	vextractf128 $0, %ymm2, %xmm6  # xmm6 = alpha
	vextractf128 $0, %ymm3, %xmm7  # xmm7 = beta

	vmovsd 0(%r18), %xmm5
	vmulsd %xmm7, %xmm5, %xmm5     # xmm5 = beta * C[i][j]
	vmulsd %xmm6, %xmm4, %xmm4     # xmm4 = alpha * d
	vaddsd %xmm5, %xmm4, %xmm4     # xmm4 = beta*C[i][j] + alpha*d
	vmovsd %xmm4, 0(%r18)

	addq $1, %r14
	jmp .Linner

.Lend_inner:
	addq $1, %r11
	jmp .Louter

.Ldone:
	vzeroupper
	popq %rbx
	ret

	.size syrk, .-syrk
