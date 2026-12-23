	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments:
	# %rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# %rdx = A
	# %rcx = B
	# %r8   = tmp (unused)
	# %r9   = x
	# 8(%rsp) = y

	# Save callee-saved registers
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	# Setup pointers and counts
	movq   %rdi, %r12          # r12 = n (count of elements in row)
	movq   %rdx, %r13          # r13 = A base
	movq   %rcx, %r14          # r14 = B base
	movq   %r9,  %r15          # r15 = x base
	movq   8(%rsp), %rbx       # rbx = y base

	# Outer loop counter
	movq   %r12, %r11          # r11 = i (0 to n-1)

.Louter_loop:
	cmpq   %r12, %r11          # if i >= n, exit
	jge    .Ldone

	# Initialize accumulators for A (ymm0-ymm3) and B (ymm4-ymm7)
	vxorpd %ymm0, %ymm0, %ymm0
	vxorpd %ymm1, %ymm1, %ymm1
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3
	vxorpd %ymm4, %ymm4, %ymm4
	vxorpd %ymm5, %ymm5, %ymm5
	vxorpd %ymm6, %ymm6, %ymm6
	vxorpd %ymm7, %ymm7, %ymm7

	# Setup pointers for this row
	movq   %r13, %rax          # rax = current A row
	movq   %r14, %rcx          # rcx = current B row
	movq   %r15, %rsi          # rsi = x base (constant for row)
	movq   %rbx, %r8           # r8 = current y element

	# Compute number of 16-element blocks (n / 16)
	movq   %r12, %r10
	shr    $4, %r10            # r10 = n / 16

.Linner_loop:
	cmpq   $0, %r10
	je     .Lscalar_loop

	# Load 4 chunks of A (16 doubles)
	vmovupd  0(%rax), %ymm8
	vmovupd 32(%rax), %ymm9
	vmovupd 64(%rax), %ymm10
	vmovupd 96(%rax), %ymm11

	# Load 4 chunks of X (16 doubles)
	vmovupd  0(%rsi), %ymm12
	vmovupd 32(%rsi), %ymm13
	vmovupd 64(%rsi), %ymm14
	vmovupd 96(%rsi), %ymm15

	# FMA for A: ymm0..3 += A * X
	vfmadd213pd %ymm8,  %ymm12, %ymm0
	vfmadd213pd %ymm9,  %ymm13, %ymm1
	vfmadd213pd %ymm10, %ymm14, %ymm2
	vfmadd213pd %ymm11, %ymm15, %ymm3

	# Load 4 chunks of B (16 doubles)
	vmovupd  0(%rcx), %ymm8
	vmovupd 32(%rcx), %ymm9
	vmovupd 64(%rcx), %ymm10
	vmovupd 96(%rcx), %ymm11

	# Load 4 chunks of X again (reuse, as we consumed them? No, vmovupd doesn't modify memory. But we reloaded into same regs. We can just reuse ymm12-15? No, we overwrote ymm8-11. ymm12-15 are still valid from previous load?
	# Wait, we loaded X into ymm12-15. Then we did FMA for A. Now we load B into ymm8-11.
	# We still need X for B. Since ymm12-15 still hold X from the previous step (we didn't modify them), we can reuse them!
	# However, to be safe and clear, let's just use the existing ymm12-15.
	
	# FMA for B: ymm4..7 += B * X
	vfmadd213pd %ymm8,  %ymm12, %ymm4
	vfmadd213pd %ymm9,  %ymm13, %ymm5
	vfmadd213pd %ymm10, %ymm14, %ymm6
	vfmadd213pd %ymm11, %ymm15, %ymm7

	# Advance pointers
	addq   $128, %rax          # A += 16 doubles
	addq   $128, %rcx          # B += 16 doubles
	addq   $128, %rsi          # X += 16 doubles
	decq   %r10
	jmp    .Linner_loop

.Lscalar_loop:
	# Handle remainder (n % 16 elements)
	movq   %r12, %r10
	andq   $15, %r10           # r10 = n % 16

.Lscalar_body:
	cmpq   $0, %r10
	je     .Lreduce

	# Load scalar A, B, X
	vmovsd 0(%rax), %xmm8      # xmm8 = A[i]
	vmovsd 0(%rcx), %xmm9      # xmm9 = B[i]
	vmovsd 0(%rsi), %xmm10     # xmm10 = X[i]

	# Calculate products
	vmulsd %xmm8, %xmm10, %xmm11  # xmm11 = A*X
	vmulsd %xmm9, %xmm10, %xmm12  # xmm12 = B*X

	# Add to accumulator ymm0[0] and ymm4[0]
	# We extract low 128, add, insert back
	vextractf128 %xmm13, %ymm0, 0
	vaddsd   %xmm11, %xmm13, %xmm13
	vinsertf128 %ymm0, %xmm13, 0

	vextractf128 %xmm13, %ymm4, 0
	vaddsd   %xmm12, %xmm13, %xmm13
	vinsertf128 %ymm4, %xmm13, 0

	addq   $8, %rax
	addq   $8, %rcx
	addq   $8, %rsi
	decq   %r10
	jmp    .Lscalar_body

.Lreduce:
	# Reduce A accumulators (ymm0-ymm3) to scalar in xmm13
	vaddpd   %ymm1, %ymm0, %ymm0
	vaddpd   %ymm2, %ymm0, %ymm0
	vaddpd   %ymm3, %ymm0, %ymm0
	vextractf128 %xmm13, %ymm0, 0
	vextractf128 %xmm14, %ymm0, 1
	vaddpd   %xmm14, %xmm13, %xmm13
	vextractf128 %xmm14, %xmm13, 0
	vshufpd  $0x1, %xmm14, %xmm14, %xmm14
	vaddsd   %xmm14, %xmm13, %xmm13  # xmm13[0] = sum_A

	# Reduce B accumulators (ymm4-ymm7) to scalar in xmm14
	vaddpd   %ymm5, %ymm4, %ymm4
	vaddpd   %ymm6, %ymm4, %ymm4
	vaddpd   %ymm7, %ymm4, %ymm4
	vextractf128 %xmm15, %ymm4, 0
	vextractf128 %xmm14, %ymm4, 1
	vaddpd   %xmm14, %xmm15, %xmm14
	vextractf128 %xmm14, %xmm14, 0
	vshufpd  $0x1, %xmm14, %xmm14, %xmm14
	vaddsd   %xmm14, %xmm15, %xmm15  # Wait, I overwrote xmm14. Let's be careful.
	# Let's redo B reduction cleanly to avoid confusion.
	
	# Redo B Reduction properly:
	# We already did vaddpd ymm5..7 into ymm4. So ymm4 holds the vector sum.
	vextractf128 %xmm14, %ymm4, 0
	vextractf128 %xmm15, %ymm4, 1
	vaddpd   %xmm15, %xmm14, %xmm14
	vextractf128 %xmm15, %xmm14, 0
	vshufpd  $0x1, %xmm15, %xmm15, %xmm15
	vaddsd   %xmm15, %xmm14, %xmm14  # xmm14[0] = sum_B

	# Compute y[i] = alpha * sum_A + beta * sum_B
	# alpha in xmm0, beta in xmm1
	vmulsd   %xmm13, %xmm0, %xmm15  # xmm15 = alpha * sum_A
	vmulsd   %xmm14, %xmm1, %xmm13  # xmm13 = beta * sum_B
	vaddsd   %xmm13, %xmm15, %xmm15  # xmm15 = result

	# Store to y
	movsd    %xmm15, 0(%r8)

	# Advance to next row
	addq   %r12, %r13          # A base += n
	addq   %r12, %r14          # B base += n
	addq   $8, %rbx            # y base += 1 double
	incq   %r11                # i++
	jmp    .Louter_loop

.Ldone:
	vzeroupper
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret

	.size gesummv, .-gesummv
