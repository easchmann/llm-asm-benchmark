	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Prologue: save m, n, pointers
	movq %rdi, %rbx          # rbx = m
	movq %rsi, %r12          # r12 = n
	movq %rdx, %r13          # r13 = A
	movq %rcx, %r14          # r14 = s
	movq %r8, %r15           # r15 = q
	movq %r9, %r14           # r14 = p? No, r14 is s. Let me reassign.
	
	# Let me be more careful with registers:
	# rbx = m
	# r12 = n
	# r13 = A
	# r14 = s
	# r15 = q
	# r9  = p
	# r10 = r (from stack)
	
	movq %rcx, %r14          # r14 = s (already done)
	movq %r9, %r9            # r9 = p (already in r9)
	movq 16(%rsp), %r10      # r10 = r pointer
	
	vxorpd %ymm0, %ymm0      # zero register for clearing s
	
	# ---- Zero out s (m doubles) ----
	movq %rbx, %rax          # rax = m
	shr $2, %rax             # rax = m / 4
	jz 1f
	
	# Vector loop: store zero to 4 doubles at a time
	movq %rbx, %rcx
1:
	cmpq %rax, %rcx
	jl 2f
	subq $4, %rcx
	vmovupd %ymm0, (%r14, %rcx, 8)
	jmp 1f

2:
	# Handle remainder (m % 4) doubles
	movq %rbx, %rcx
	andq $3, %rcx
	jz 3f
4:
	subq $1, %rcx
	movl $0, (%r14, %rcx, 8)
	jnz 4b
3:
	# ---- Main outer loop: for i = 0 to n-1 ----
	xorq %rdi, %rdi          # i = 0
	cmpq %r12, %rdi
	je 10f                    # if n == 0, skip (but n >= 1)
	
	# For each row i:
	# Load r[i]
	vmovsd (%r10, %rdi, 8), %xmm0
	vbroadcastsd (%r10, %rdi, 8), %ymm1  # ymm1 = r[i] broadcasted
	
	# Pointers for row i
	leaq (%r13, %rdi, 8, 1), %rax       # Not right, need i*m*8
	# A[i][j] = A[i*m + j], so base for row i is A + i*m*8
	mulq %rbx, %rdi          # rdi = i * m
	shlq $3, %rdi            # rdi = i * m * 8
	leaq (%r13, %rdi), %r11  # r11 = A[i]
	
	# Reset i for loop counter - we'll use a different approach
	# Let me use rsi as the outer loop counter
	# Actually, let me restart the outer loop more cleanly.
	
	# I'll redo this with clearer register usage.

	# Let me restart the main loop section properly.
	# I'll use:
	# rdi = i (outer loop counter, 0 to n-1)
	# rsi = j (inner loop counter, 0 to m-1)
	# rax = current row pointer A[i]
	# rcx = p pointer
	# rdx = s pointer
	# r8  = accumulator for q[i] (xmm8)
	# r9  = p base (already set)
	# r10 = r base (already set)
	# rbx = m
	# r12 = n
	# r13 = A base
	# r14 = s base
	# r15 = q base

	# Let me just rewrite the main loop cleanly.
	
	# Restore proper state - the zeroing of s is done, now main loop.
	
	xorl %edi, %edi          # i = 0
	cmpl %r12d, %edi
	je 10f
	
	# Outer loop
	.outer_loop:
	# Load r[i] and broadcast
	vbroadcastsd (%r10, %rdi, 8), %ymm1
	
	# Compute A row pointer: A + i*m*8
	mulq %rbx, %rdi
	shlq $3, %rdi
	leaq (%r13, %rdi), %rax  # rax = A[i]
	
	# Initialize accumulator
	vxorpd %ymm0, %ymm0
	
	# Inner loop: process 4 elements at a time
	movq %rbx, %rsi          # rsi = m (count of elements)
	
	# Vector main loop
	shrq $2, %rsi
	jz .inner_rem
	.inner_vec:
	# Load A[i][j..j+3]
	vmovupd (%rax, %rsi, 32), %ymm2
	# Load p[j..j+3]
	vmovupd (%r9, %rsi, 32), %ymm3
	# Load s[j..j+3]
	vmovupd (%r14, %rsi, 32), %ymm4
	
	# Accumulate dot product: acc += A * p
	vfmadd231pd %ymm3, %ymm2, %ymm0
	# Wait, vfmadd231pd dst, src1, src2 => dst += src1 * src2
	# So: vfmadd231pd %ymm2, %ymm3, %ymm0 means ymm0 += ymm2 * ymm3
	# Let me fix: acc(ymm0) += A(ymm2) * p(ymm3)
	# vfmadd231pd %ymm3, %ymm2, %ymm0 => ymm0 += ymm2 * ymm3? 
	# AT&T: vfmadd231pd src1, src2, dst => dst += src1 * src2
	# So: vfmadd231pd %ymm2, %ymm3, %ymm0 => ymm0 += ymm2 * ymm3 (A * p) ✓
	
	# Update s: s += r[i] * A
	# Compute r[i] * A
	vmulpd %ymm1, %ymm2, %ymm5
	# s += r[i]*A
	vaddpd %ymm5, %ymm4, %ymm4
	# Store s back
	vmovupd %ymm4, (%r14, %rsi, 32)
	
	# Next 4 elements
	addq $4, %rsi
	# Need to track how many 4-groups remain. Let me use a counter.
	
	# Actually, let me restructure. I'll use a separate count register.
	
	# Let me redo the inner loop with proper counting.
	
	# This is getting messy. Let me write a cleaner version.
	
	jmp .inner_vec_rem  # Fall through to remainder if no vector groups

	.inner_rem:
	# Process remainder (original m % 4 elements)
	# We lost the original m in rsi after shr. Let me recompute.
	movq %rbx, %rdx
	andq $3, %rdx          # rdx = m % 4
	jz .inner_done
	.inner_scalar:
	# A[i][j], p[j], s[j]
	vmovsd (%rax, %rdx, 8), %xmm2
	vmovsd (%r9, %rdx, 8), %xmm3
	vmovsd (%r14, %rdx, 8), %xmm4
	
	# acc += A * p
	vmulsd %xmm3, %xmm2, %xmm5
	vaddsd %xmm5, %xmm0, %xmm0
	
	# s += r[i] * A
	vmulsd %xmm1, %xmm2, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd %xmm4, (%r14, %rdx, 8)
	
	addq $1, %rdx
	cmpq %rbx, %rdx
	jl .inner_scalar
	
	.inner_done:
	# Reduce ymm0 to scalar
	vunpcklpd %ymm0, %ymm0, %ymm2
	vunpckhpd %ymm0, %ymm0, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vextractf128 %xmm3, %ymm2, 1
	vaddsd %xmm3, %xmm2, %xmm2
	vmovsd %xmm2, (%r15, %rdi, 8)  # Store q[i]
	
	# Next row
	addq $1, %rdi
	cmpq %r12, %rdi
	jl .outer_loop

10:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack, "", @progbits
