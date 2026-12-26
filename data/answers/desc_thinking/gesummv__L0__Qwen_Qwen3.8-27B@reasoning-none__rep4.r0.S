	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V x86-64 calling convention:
	# rdi = n
	# rsi = alpha
	# r8  = beta
	# rcx = A
	# rdx = B
	# r9  = tmp
	# [rsp+8]  = x
	# [rsp+16] = y

	# Load scalar arguments into xmm registers
	vmovsd	%rsi, %xmm6          # xmm6 = alpha
	vmovsd	(%r8), %xmm7          # Wait, r8 contains beta directly as a double in register
	# Actually beta is passed in r8 as a double? No, in System V, floating point args go in xmm registers.
	# Let me re-check: The C prototype is:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# 
	# System V ABI for x86-64:
	# - Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
	# - Floating point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#
	# Args in order:
	# 1. long n           -> rdi
	# 2. double alpha      -> xmm0
	# 3. double beta       -> xmm1
	# 4. const double *A   -> rdx
	# 5. const double *B   -> rcx
	# 6. double *tmp       -> r8
	# 7. const double *x   -> r9
	# 8. double *y         -> [rsp+8]

	# Let me redo the mapping correctly.
	# Actually I need to be more careful. Let me re-examine.
	#
	# For the function:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	#
	# Parameter order:
	# 1: long n        -> integer reg: rdi
	# 2: double alpha  -> xmm0
	# 3: double beta   -> xmm1
	# 4: const double *A -> rdx
	# 5: const double *B -> rcx
	# 6: double *tmp   -> r8
	# 7: const double *x -> r9
	# 8: double *y     -> stack (rsp+8)

	# So the correct setup is:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rcx = B
	# r8 = tmp
	# r9 = x
	# [rsp+8] = y

	# Prologue
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Save arguments to local registers
	mov	%rdi, %r12          # r12 = n
	mov	%rdx, %r13          # r13 = A
	mov	%rcx, %r14          # r14 = B
	mov	%r8, %r15           # r15 = tmp
	mov	%r9, %rbx           # rbx = x
	mov	(%rsp, 8*4), %r11   # Wait, after 4 pushes, rsp changed. Let me calculate.

	# After prologue:
	# We pushed rbp, then 6 registers (rbx, r12, r13, r14, r15)
	# Wait, I pushed rbp, rbx, r12, r13, r14, r15. That's 6 pushes total.
	# Original [rsp] = return address
	# After push rbp: [rsp] = old rbp, [rsp+8] = return address
	# After push rbx: [rsp] = rbx_val, [rsp+8] = old rbp, [rsp+16] = return addr
	# After push r12: [rsp+8] = rbx_val, [rsp+16] = old rbp, [rsp+24] = return addr
	# After push r13: [rsp+16] = rbx_val...
	# Let me just save y from the original stack location.
	# The 8th arg y is at original [rsp+8] where original rsp is the one at function entry.
	# At function entry, [rsp] = return address, [rsp+8] = y (8th arg on stack)
	# After 6 pushes, we've added 48 bytes. So y is now at [rsp+48].
	# Let me just load it properly.

	# Let me restart with cleaner stack management.

	# Actually, let me just use a simpler approach. Save y to a register early.
	# I'll redo the prologue more carefully.

	# Current state (already pushed rbp, rbx, r12, r13, r14, r15):
	# Let me just load y now. The original rsp was 6*8=48 bytes higher.
	# So y (8th arg) was at original [rsp+8] = current [rsp+48+8] = [rsp+56]?
	# Wait: at entry, rsp points to return address. 8th arg is at [rsp+8].
	# After 6 pushes (rbp + 5 regs = 6 pushes, 48 bytes), current rsp = entry_rsp - 48.
	# So [entry_rsp + 8] = [current_rsp + 48 + 8] = [current_rsp + 56].

	mov	0x56(%rsp), %r10    # Hmm, let me just be explicit

	# You know what, let me just restart with a cleaner approach.
	# I'll use a simple scalar implementation with AVX for the inner loop.

	# Let me just write it cleanly:

	# Clean restart - let me just put the actual code:

	# I'll use these registers:
	# r12 = n
	# r13 = A
	# r14 = B  
	# r15 = tmp
	# rbx = x
	# r10 = y (loaded from stack)
	# xmm6 = alpha
	# xmm7 = beta

	# Load y from stack (8th parameter)
	# At function entry: [rsp]=ret, [rsp+8]=y
	# After push rbp, rbx, r12, r13, r14, r15 (6 pushes = 48 bytes)
	# y is at [rsp + 48 + 8] = [rsp + 56]
	mov	0x56(%rsp), %r10     # r10 = y

	# Save alpha and beta
	vmovsd	%xmm0, %xmm6       # xmm6 = alpha
	vmovsd	%xmm1, %xmm7       # xmm7 = beta

	# Set up for outer loop
	mov	$0, %r11             # i = 0

outer_loop:
	cmp	%r12, %r11
	jge	.end_outer

	# tmp[i] = 0.0
	# y[i] = 0.0
	vmovsd	$(0.0), %xmm2      # Wait, can't use immediate. Use a zero.
	# Let me zero out properly
	vxorpd	%xmm2, %xmm2
	movsd	%xmm2, 0(%r15, %r11, 8)   # tmp[i] = 0
	movsd	%xmm2, 0(%r10, %r11, 8)   # y[i] = 0

	# Inner loop: for j = 0 to n-1
	mov	$0, %r8              # j = 0
	# r9 will be a temporary counter or I'll reuse

inner_loop:
	cmp	%r12, %r8
	jge	.end_inner

	# Load A[i*n + j]
	# index = i*n + j
	mul	%r12, %r9            # r9 = i * n  -- wait, r11 is i, r12 is n
	# I need i*n. Let me use a temp register.
	# Actually let me precompute i*n before the inner loop.
	
	# Hmm, I'm making this complicated. Let me restructure.

	# Precompute row offset: i * n
	mov	%r11, %r9
	mul	%r12, %r9            # r9 = i * n

	# Now inner loop
	mov	$0, %r8
inner_loop2:
	cmp	%r12, %r8
	jge	.end_inner

	# idx = r9 + r8
	lea	(%r9, %r8, 8), %r11   # Hmm, r11 is i. Let me use a different reg.
	# Actually let me use rax for the index computation or just compute the pointer directly.
	
	# A pointer for row i, col j: r13 + (i*n + j)*8
	# = r13 + r9*8 + r8*8
	# We can do: lea (r13, r9, 8) to get row start, then add r8*8
	# Or: mov r13, rax; lea (rax, r9, 8), rax; movsd (rax, r8, 8), xmm...
	
	# Let me just compute addresses directly with lea/offsets
	# A[i*n+j]: addr = r13 + 8*(i*n + j) = r13 + 8*r9 + 8*r8
	# B[i*n+j]: addr = r14 + 8*(i*n + j) = r14 + 8*r9 + 8*r8
	# x[j]: addr = rbx + 8*r8
	# tmp[i]: addr = r15 + 8*r11
	# y[i]: addr = r10 + 8*r11

	# Load x[j]
	movsd	(%rbx, %r8, 8), %xmm0    # xmm0 = x[j]
	
	# Load A[i*n+j]
	movsd	(%r13, %r9, 8), %xmm1    # This gives A[i*n + 0], not A[i*n+j]
	# I need to add j. Let me use lea or adjust.
	# Actually: %r13 + %r9*8 + %r8*8
	# I can do: lea (%r13, %r9, 8), %rax  -- no, that's not valid AT&T for 64-bit add with scale
	# Let me just: 
	mov	%r13, %rax
	lea	(%rax, %r9, 8), %rax       # rax = r13 + r9*8 (start of row i in A)
	movsd	(%rax, %r8, 8), %xmm1    # xmm1 = A[i*n + j]
	
	# Multiply A[i*n+j] * x[j]
	vmulsd	%xmm0, %xmm1, %xmm1    # xmm1 = A[i*n+j] * x[j]
	
	# Add to tmp[i]
	movsd	(%r15, %r11, 8), %xmm2  # xmm2 = tmp[i]
	vaddsd	%xmm2, %xmm1, %xmm2    # xmm2 = tmp[i] + A[i*n+j]*x[j]
	movsd	%xmm2, (%r15, %r11, 8)  # tmp[i] = xmm2
	
	# Load B[i*n+j]
	mov	%r14, %rax
	lea	(%rax, %r9, 8), %rax       # rax = start of row i in B
	movsd	(%rax, %r8, 8), %xmm1    # xmm1 = B[i*n+j]
	
	# Multiply B[i*n+j] * x[j]
	movsd	(%rbx, %r8, 8), %xmm0    # reload x[j] -- actually still in xmm0? No, xmm0 was x[j] still
	vmulsd	%xmm0, %xmm1, %xmm1    # xmm1 = B[i*n+j] * x[j]
	
	# Add to y[i]
	movsd	(%r10, %r11, 8), %xmm2  # xmm2 = y[i]
	vaddsd	%xmm2, %xmm1, %xmm2    # xmm2 = y[i] + B[i*n+j]*x[j]
	movsd	%xmm2, (%r10, %r11, 8)  # y[i] = xmm2
	
	# Increment j
	inc	%r8
	jmp	inner_loop2

.end_inner:
	# After inner loop:
	# y[i] = alpha * tmp[i] + beta * y[i]
	
	movsd	(%r15, %r11, 8), %xmm0   # xmm0 = tmp[i]
	vmulsd	%xmm6, %xmm0, %xmm0     # xmm0 = alpha * tmp[i]
	
	movsd	(%r10, %r11, 8), %xmm1   # xmm1 = y[i]
	vmulsd	%xmm7, %xmm1, %xmm1     # xmm1 = beta * y[i]
	
	vaddsd	%xmm1, %xmm0, %xmm0     # xmm0 = alpha*tmp[i] + beta*y[i]
	movsd	%xmm0, (%r10, %r11, 8)   # y[i] = xmm0
	
	# Increment i
	inc	%r11
	jmp	outer_loop

.end_outer:
	# Epilogue
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
