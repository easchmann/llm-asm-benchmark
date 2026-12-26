	.section .text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# System V AMD64 ABI
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdx = A
	# %rcx = B
	# %r8  = tmp
	# %r9  = x
	# stack[%rsp+8] = y

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	# Load arguments
	movq %rdi, %r12        # r12 = n
	movq %rdx, %r13        # r13 = A
	movq %rcx, %r14        # r14 = B
	movq %r8,  %r15        # r15 = tmp
	movq %r9,  %rbx        # rbx = x
	movq 8(%rsp+48), %r11  # r11 = y (6 pushes * 8 = 48, original y was at rsp+8, so now at rsp+48+8=56... wait)
	# Let's recalculate: after 6 pushes, rsp decreased by 48.
	# Original rsp (call it rsp0):
	# rsp0+0: return addr
	# rsp0+8: y
	# Current rsp = rsp0 - 48
	# So y is at current rsp + 48 + 8 = rsp + 56
	movq 56(%rsp), %r11    # r11 = y

	# Compute stride = n * 8 bytes
	movq %r12, %rax
	shlq $3, %rax
	movq %rax, %r10        # r10 = stride

	# Outer loop counter
	movq $0, %r9           # r9 = i

.Louter:
	cmpq %r12, %r9
	je .Ldone

	# Compute row offset = i * stride
	movq %r9, %rax
	mulq %r12
	shlq $3, %rax          # rax = i * n * 8

	# Set up pointers for this row
	leaq (%r13,%rax), %r8   # r8  = pA (start of row i in A)
	leaq (%r14,%rax), %rcx  # rcx = pB (start of row i in B)
	leaq (%r15,%r9,8), %r15 # r15 = pT (tmp + i*8)
	leaq (%r11,%r9,8), %r11 # r11 = pY (y + i*8)

	# Initialize accumulators (128-bit for scalar, will extend to 256-bit in vector loop)
	vxorpd %xmm2, %xmm2     # acc_A = 0
	vxorpd %xmm3, %xmm3     # acc_B = 0

	# Inner loop pointers
	movq %r8,  %r14         # r14 = pA (current)
	movq %rcx, %r13         # r13 = pB (current)
	movq %rbx, %r10         # r10 = pX (current)

	# Number of elements for inner loop
	movq %r12, %r15         # r15 = n (temporary)
	# Wait, r15 is pT. We need to save pT.
	# Let's use r15 for pT and use a different register for n in inner loop.
	# Actually, we can just use r12 directly for the count.
	# Let's set up the vector loop count.

	movq %r12, %rax
	shrq $2, %rax           # rax = n / 4
	movq %rax, %r15         # r15 = vec_count (temporarily)

	# If vec_count > 0, do vector loop
	testq %r15, %r15
	jz .Lscalar_start

.Lvector_loop:
	vmovupd (%r14), %ymm4    # load 4 doubles from A row
	vmovupd (%r13), %ymm5    # load 4 doubles from B row
	vmovupd (%r10), %ymm6    # load 4 doubles from x
	vmulpd  %ymm6, %ymm4, %ymm4   # A * x
	vaddpd  %ymm4, %ymm2, %ymm2   # acc_A += A*x
	vmulpd  %ymm6, %ymm5, %ymm5   # B * x
	vaddpd  %ymm5, %ymm3, %ymm3   # acc_B += B*x
	addq $32, %r14           # pA += 32
	addq $32, %r13           # pB += 32
	addq $32, %r10           # pX += 32
	decq %r15
	jnz .Lvector_loop

	# Reduce 256-bit accumulators to 128-bit
	vextractf128 $1, %ymm2, %xmm4  # high 128 of acc_A
	vaddpd %xmm4, %xmm2, %xmm2    # acc_A_low + acc_A_high (2 doubles)
	vextractf128 $1, %ymm3, %xmm5  # high 128 of acc_B
	vaddpd %xmm5, %xmm3, %xmm3    # acc_B_low + acc_B_high (2 doubles)

.Lscalar_start:
	# Compute remaining elements: n % 4
	movq %r12, %rax
	andq $3, %rax           # rax = n % 4

.Lscalar_loop:
	testq %rax, %rax
	jz .Lcompute_y
	vmovsd (%r14), %xmm4    # A[i][j]
	vmovsd (%r10), %xmm5    # x[j]
	vmulsd %xmm5, %xmm4, %xmm4
	addsd  %xmm4, %xmm2     # acc_A += A*x

	vmovsd (%r13), %xmm4    # B[i][j]
	vmulsd %xmm5, %xmm4, %xmm4
	addsd  %xmm4, %xmm3     # acc_B += B*x

	addq $8, %r14
	addq $8, %r13
	addq $8, %r10
	decq %rax
	jnz .Lscalar_loop

.Lcompute_y:
	# Reduce 128-bit acc_A (2 doubles) to scalar
	movhlps %xmm2, %xmm4    # xmm4 = acc_A[1]
	addsd   %xmm4, %xmm2    # xmm2 = acc_A[0] + acc_A[1]

	# Reduce 128-bit acc_B (2 doubles) to scalar
	movhlps %xmm3, %xmm5    # xmm5 = acc_B[1]
	addsd   %xmm5, %xmm3    # xmm3 = acc_B[0] + acc_B[1]

	# Store tmp[i] = acc_A
	movsd %xmm2, (%r15)

	# y[i] = alpha * acc_A + beta * acc_B
	vmulsd %xmm2, %xmm0, %xmm4  # alpha * acc_A
	vmulsd %xmm3, %xmm1, %xmm5  # beta * acc_B
	addsd  %xmm5, %xmm4           # alpha*acc_A + beta*acc_B
	movsd  %xmm4, (%r11)

	# Next row
	incq %r9
	jmp .Louter

.Ldone:
	vzeroupper
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gesummv, .-gesummv
