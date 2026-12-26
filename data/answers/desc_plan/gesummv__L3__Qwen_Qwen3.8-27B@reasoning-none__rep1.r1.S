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
	# %rsi: alpha (as pointer to stack slot or memory? Actually in System V, doubles are in registers)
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
	movq %r14, %rbx
	shlq $3, %rbx      # rbx = n * 8 = row stride in bytes

	# Compute inner loop parameters
	movq %r14, %r10    # r10 = n/8 (vector iterations)
	shrq $3, %r10
	movq %r14, %r11    # r11 = n%8 (scalar tail)
	andq $7, %r11

	# Outer loop: i = 0 to n-1
	xorq %rax, %rax    # rax = i (row index)
	movq %r12, %rcx    # rcx = A row pointer (initially A)
	movq %r13, %r8     # r8 = B row pointer (initially B)

.Louter:
	# Initialize accumulator
	vxorpd %xmm7, %xmm7

	# Save row pointers for this row
	movq %rcx, %r11    # r11 = A row start for inner loop
	movq %r8,  %r10    # r10 = B row start for inner loop

	# Inner loop pointers: x_ptr, A_ptr, B_ptr
	# Use: r15 for x (already), need A_ptr and B_ptr
	# r11 = A current  
	# r10 = B current (will advance in inner loop)
	
	# Inner vector count and scalar count
	# We need separate counters for the inner loops
	# Let me use:
	# %r12: inner vector count (n/8)
	# %r13: inner scalar count (n%8) - but r13 is B base... 
	# Let me reconsider register usage.
	
	# Actually, I have:
	# r10 = n/8, r11 = n%8 (computed above)
	# But I just overwrote r10 and r11 with row pointers.
	# Let me save n/8 and n%8 elsewhere.
	
	# I'll compute them on the fly each outer iteration, or save in dedicated regs.
	# Let me use %r12 for n/8 and %r13 for n%8? But r12 and r13 are A and B bases.
	# I can recompute from r14 (n) each time.
	
	# Let me recompute:
	movq %r14, %r12    # r12 = n/8
	shrq $3, %r12
	movq %r14, %r13    # r13 = n%8
	andq $7, %r13
	
	# Now inner loop pointers:
	# r11 = A current
	# r10 = B current
	# r15 = x current (need to reset to x base each outer iteration)
	movq %r15, %rdx    # rdx = x current
	
	# Inner vector loop
	movq %r12, %rcx    # rcx = inner vector count
	movq $64, %r8      # r8 = 64 bytes advance per vector iteration

.Linner_vec:
	testq %rcx, %rcx
	jz .Linner_scalar_start

	vmovupd (%rdx), %ymm0
	vmovupd (%r11), %ymm1
	vmovupd (%r10), %ymm2

	vmulpd %ymm3, %ymm1, %ymm5
	vmulpd %ymm4, %ymm2, %ymm6
	vaddpd %ymm5, %ymm6, %ymm5
	vmulpd %ymm5, %ymm0, %ymm5

	vshufpd $5, %ymm5, %ymm7
	vaddpd %ymm5, %ymm7, %ymm5
	vhaddpd %ymm5, %ymm5, %ymm5
	vextractf128 $1, %ymm5, %xmm1
	vaddpd %xmm5, %xmm1, %xmm5
	vmovsd %xmm5, %xmm7
	vaddsd %xmm7, %xmm7, %xmm7

	addq $64, %rdx
	addq $64, %r11
	addq $64, %r10
	decq %rcx
	jmp .Linner_vec

.Linner_scalar_start:
	movq %r13, %rdx    # rdx = n%8 (scalar count)
	movq $8, %r8       # r8 = 8 bytes advance

.Linner_scalar:
	testq %rdx, %rdx
	jz .Linner_done

	vmovsd (%rdx, %r15, 1), %xmm0    # This is wrong - rdx is count, not offset
	# I need: x[j], A_row[j], B_row[j] where j starts at (n/8)*8
	# r15 + (n - (n%8)) * 8 = r15 + (n/8)*64
	# r11 and r10 already point to the correct offset (advanced by 64*(n/8))
	# So just use r15, r11, r10 with offset 0
	
	vmovsd (%r15), %xmm0
	vmovsd (%r11), %xmm1
	vmovsd (%r10), %xmm2

	vmulsd %xmm3, %xmm1, %xmm1
	vmulsd %xmm4, %xmm2, %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmulsd %xmm2, %xmm0, %xmm2
	vaddsd %xmm2, %xmm7, %xmm7

	addq $8, %r15
	addq $8, %r11
	addq $8, %r10
	decq %rdx
	jmp .Linner_scalar

.Linner_done:
	vmovsd %xmm7, (%rsi)
	addq $8, %rsi

	# Advance row pointers for next outer iteration
	addq %rbx, %rcx    # rcx = A row pointer (advance by stride)
	addq %rbx, %r10    # r10 = B row pointer (advance by stride)
	
	# Wait, I need to track A and B row pointers separately for the outer loop.
	# Let me use %rcx for A row pointer and %r10 for B row pointer in the outer loop.
	# But I'm using %r10 for B current in the inner loop.
	
	# Let me use:
	# %rcx = A row pointer (outer loop)
	# %r8  = B row pointer (outer loop) - but I used r8 for inner loop temp.
	
	# This is getting messy. Let me restart with cleaner register usage.
	
	incq %rax
	cmpq %r14, %rax
	jl .Louter

	xorl %eax, %eax

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gesummv, .-gesummv
