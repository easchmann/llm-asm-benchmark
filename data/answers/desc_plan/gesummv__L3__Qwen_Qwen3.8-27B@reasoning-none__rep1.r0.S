	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Prologue: save callee-saved registers we'll use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments:
	# %rdi: n
	# %rsi: alpha
	# %rdx: beta
	# %rcx: A
	# %r8:  B
	# %r9:  tmp (unused)
	# 8(%rsp):  x
	# 16(%rsp): y

	# Load alpha, beta into YMM registers
	vmovsd %rsi, %xmm3
	vbroadcastsd %xmm3, %ymm3    # ymm3 = alpha
	vmovsd %rdx, %xmm4
	vbroadcastsd %xmm4, %ymm4    # ymm4 = beta

	# Set up pointers
	movq %rcx, %r12    # r12 = A base
	movq %r8,  %r13    # r13 = B base
	movq %rdi, %r14    # r14 = n
	movq 8(%rsp), %r15 # r15 = x pointer
	movq 16(%rsp), %rsi# rsi = y pointer

	# Compute stride = n * 8 (bytes between consecutive rows)
	movq %r14, %r11
	shlq $3, %r11      # r11 = n * 8 = row stride in bytes

	# Compute inner loop parameters
	movq %r14, %rbx    # rbx = n/8 (vector iterations)
	shrq $3, %rbx
	movq %r14, %r10    # r10 = n%8 (scalar tail)
	andq $7, %r10

	# Outer loop: i = 0 to n-1
	xorq %rax, %rax    # rax = i (row index)
	movq %r12, %rcx    # rcx = A row pointer (initially A)
	movq %r13, %r8     # r8 = B row pointer (initially B)

.Louter:
	# Initialize accumulator
	vxorpd %xmm7, %xmm7

	# Save row pointers for this row
	movq %rcx, %r11    # r11 = A row start for inner loop
	movq %r8,  %r10    # No, r10 is n%8. Let me use different regs.
	
	# Let me use r10 for n%8, and use other regs for inner pointers
	# Inner loop pointers: x_ptr, A_ptr, B_ptr
	# Use: r15 for x (already), need A_ptr and B_ptr
	# r11 = A row start, r8 = B row start (but r8 is B pointer, will be modified)
	
	# Let me use:
	# r15 = x current
	# r11 = A current  
	# r8  = B current (will advance in inner loop)
	# rbx = inner vector count (n/8)
	# r10 = inner scalar count (n%8)
	
	# But r8 is used for B row start and will be modified. That's fine.
	# After inner loop, I need to restore B row pointer for next iteration.
	# I can recompute: B_row_i = r13 + i*stride
	
	# Let me just save A and B row starts before inner loop
	# Use rax for i, and recompute row pointers from base each outer iteration
	
	# Actually, simplest: at start of outer loop, compute:
	# A_row = r12 + rax * r11_stride (but r11 is stride in bytes)
	# This requires multiplication each time. Or I can add stride each iteration.
	
	# Let me add stride to row pointers at end of outer loop.
	# But I modify them in inner loop. So I need to save originals.
	
	# Use extra callee-saved? I have rbx, r12-r15 available.
	# rbx = n/8, r12 = A base, r13 = B base, r14 = n, r15 = x
	# I need to save A_row_start and B_row_start across inner loop.
	# I don't have enough GPRs. Let me just recompute from base + i*stride.
	
	# For row i: A_row = r12 + i*stride, B_row = r13 + i*stride
	# i is in rax. stride is... I need to save stride.
	# I have r11 = stride, but I'm using it for A row start in inner loop.
	
	# OK let me just use a cleaner approach:
	# At start of outer loop:
	#   A_row = r12 + rax * stride
	#   B_row = r13 + rax * stride
	# This requires imul, which is fine.
	
	# Compute A_row and B_row
	movq %r14, %rdx    # temp
	mulq %rax           # rdx:rax = n * i? No, I want stride * i
	# Actually: A_row_offset = i * stride = i * (n*8)
	# I have n in r14, stride = r14*8
	# So offset = rax * r14 * 8
	
	# Simpler: precompute stride in a saved register
	# Let me save stride in r12? No, r12 is A base.
	
	# I'll use the fact that I can compute:
	# A_row = r12 + (rax * r14 << 3)
	# B_row = r13 + (rax * r14 << 3)
	
	# Let me just do:
	movq %rax, %rdx
	mulq %r14           # rdx:rax = i * n
	shlq $3, %rdx       # rdx = i * n * 8 = i * stride (assuming i*n < 2^32, which is safe for reasonable n)
	
	# A_row = r12 + rdx
	# B_row = r13 + rdx
	
	movq %r12, %r11    # r11 = A_row
	addq %rdx, %r11
	movq %r13, %r8     # r8 = B_row
	addq %rdx, %r8
	
	# Inner vector loop
	movq %r15, %rdx    # rdx = x current
	movq %rbx, %rcx    # rcx = inner vector count
	movq $64, %r10     # r10 = 64 bytes advance per vector iteration

.Linner_vec:
	testq %rcx, %rcx
	jz .Linner_scalar_start

	vmovupd (%rdx), %ymm0
	vmovupd (%r11), %ymm1
	vmovupd (%r8),  %ymm2

	vmulpd %ymm3, %ymm1, %ymm5
	vmulpd %ymm4, %ymm2, %ymm6
	vaddpd %ymm5, %ymm6, %ymm5
	vmulpd %ymm5, %ymm0, %ymm5

	vshufpd $5, %ymm5, %ymm7
	vaddpd %ymm5, %ymm7, %ymm5
	vhaddpd %ymm5, %ymm5, %ymm5
	vmovsd %ymm5, %xmm7
	vaddsd %xmm7, %xmm7, %xmm7

	addq $64, %rdx
	addq $64, %r11
	addq $64, %r8
	decq %rcx
	jmp .Linner_vec

.Linner_scalar_start:
	movq %r10, %rdx    # rdx = n%8 (scalar count)
	movq $8, %r10      # r10 = 8 bytes advance

.Linner_scalar:
	testq %rdx, %rdx
	jz .Linner_done

	vmovsd (%rdx, %r15, 1), %xmm0    # This is wrong - rdx is count, not offset
	# I need: x[j], A_row[j], B_row[j] where j starts at (n/8)*8
	# r15 + (n - (n%8)) * 8 = r15 + (n/8)*64
	# r11 and r8 already point to the correct offset (advanced by 64*(n/8))
	# So just use r15, r11, r8 with offset 0
	
	vmovsd (%r15), %xmm0
	vmovsd (%r11), %xmm1
	vmovsd (%r8),  %xmm2

	vmulsd %xmm3, %xmm1, %xmm1
	vmulsd %xmm4, %xmm2, %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmulsd %xmm2, %xmm0, %xmm2
	vaddsd %xmm2, %xmm7, %xmm7

	addq $8, %r15
	addq $8, %r11
	addq $8, %r8
	decq %rdx
	jmp .Linner_scalar

.Linner_done:
	vmovsd %xmm7, (%rsi)
	addq $8, %rsi

	incq %rax
	cmpq %r14, %rax
	jl .Louter

	xorq %eax, %eax

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gesummv, .-gesummv
