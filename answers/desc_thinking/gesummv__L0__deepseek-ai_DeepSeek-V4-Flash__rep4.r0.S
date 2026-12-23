	.globl gesummv
	.text
gesummv:
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp   # align stack to 16 bytes (after pushes)

	# Arguments:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rsi = A
	# %rdx = B
	# %rcx = tmp
	# %r8  = x
	# %r9  = y

	movq %rdi, %r10          # n
	leaq (%r10,%r10,8), %r11  # 9*n (just for scale, not used directly)
	
	# Broadcast alpha and beta to ymm registers
	vbroadcastsd %xmm0, %ymm14
	vbroadcastsd %xmm1, %ymm15
	
	# Loop over i from 0 to n-1
	xorq %r11, %r11          # i = 0
	leaq (%r10,%r10,8), %r12  # stride = n (we'll compute row offsets)

.Louter_loop:
	cmpq %r10, %r11
	jge .Ldone
	
	# Clear tmp[i] and y[i] accumulators
	vxorpd %ymm0, %ymm0, %ymm0   # zero for tmp
	vxorpd %ymm1, %ymm1, %ymm1   # zero for y
	xorq %r13, %r13              # j = 0
	
	# Row offset for A and B: i*n
	movq %r11, %rax
	imulq %r10, %rax
	leaq (%rsi,%rax,8), %r14     # A_row = A + i*n*8
	leaq (%rdx,%rax,8), %r15     # B_row = B + i*n*8
	
	# Inner loop over j
.Linner_loop:
	cmpq %r10, %r13
	jge .Lend_inner
	
	# Load x[j] (scalar reuse)
	vmovsd (%r8,%r13,8), %xmm2
	vbroadcastsd %xmm2, %ymm2    # broadcast to all lanes
	
	# Load A[i*n+j]
	vmovupd (%r14,%r13,8), %ymm3   # actually only one element needed, but load 4 and use lower
	# But we must only use one element per iteration; let's do scalar:
	# Let's better approach: use scalar loads and FMA instructions
	# We'll restructure to use scalar.
	# Instead, do scalar multiply-add using SSE2/AVX scalar forms.
	# Use vfmadd231sd: tmp += A * x
	vmovsd (%r14,%r13,8), %xmm3
	vfmadd231sd %xmm3, %xmm2, %xmm0   # tmp += A*x
	vmovsd (%r15,%r13,8), %xmm4
	vfmadd231sd %xmm4, %xmm2, %xmm1   # y += B*x
	
	incq %r13
	jmp .Linner_loop
	
.Lend_inner:
	# Final: y[i] = alpha * tmp[i] + beta * y[i]
	vmulsd %xmm14, %xmm0, %xmm0   # alpha * tmp
	vfmadd231sd %xmm15, %xmm1, %xmm0  # + beta * y
	vmovsd %xmm0, (%r9,%r11,8)    # store y[i]
	
	incq %r11
	jmp .Louter_loop
	
.Ldone:
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
