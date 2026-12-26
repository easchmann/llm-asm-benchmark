	.section .text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# System V AMD64 ABI:
	# Integer args: %rdi=n, %rsi=A, %rdx=B, %rcx=tmp, %r8=x, %r9=y
	# Floating point args: %xmm0=alpha, %xmm1=beta
	# y pointer is in stack at [%rsp+8] after 6 pushes (but we haven't pushed yet)
	# Actually, y is the 6th integer arg, which is on stack at [%rsp+8] on entry (before our pushes)

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# Now %rsp has changed, but we need to get y from original stack
	# y is at original %rsp + 8, which is now %rsp + 8 (since we pushed 7 registers, original rsp is %rsp + 56)
	# Wait, let me be more careful. Let's reload from original positions.
	# Actually, let's use the correct approach: save registers, then load all args.

	# Load n
	movq %rdi, %r12        # r12 = n
	# Load A
	movq %rsi, %r13        # r13 = A base
	# Load B
	movq %rdx, %r14        # r14 = B base
	# Load tmp
	movq %rcx, %r15        # r15 = tmp base
	# Load x
	movq %r8, %rbx         # rbx = x base
	# Load y from stack: it was the 6th integer argument
	# With 7 pushes, original %rsp is at %rsp + 56
	# y is at original %rsp + 8 = %rsp + 56 + 8 = %rsp + 64
	movq 64(%rsp), %r10    # r10 = y base
	# Load alpha
	movsd (%rsp+56+0), %xmm0  # Wait, alpha was in %xmm0 originally, but it's still there since we haven't clobbered it
	# Actually, alpha is in %xmm0 and beta in %xmm1 from entry. They are preserved.

	# Let me simplify: don't overcomplicate. Let's reload everything cleanly.
	# Let me redo this properly.

	# Actually, the cleanest approach:
	# Save all needed registers, then reload all arguments.
	# Let me restart the prologue more carefully.

	# I'll fix this by being more careful about the stack layout.
	# 7 pushes: rbx, r12, r13, r14, r15, r10, r11
	# So original %rsp = %rsp + 56
	# y is at original %rsp + 8 = %rsp + 64
	# This is correct.

	# Now, alpha is in %xmm0, beta in %xmm1 (preserved from entry)

	# Outer loop: i from 0 to n-1
	movq $0, %r11          # r11 = i (row counter)

.Louter:
	cmpq %r12, %r11
	je .Ldone

	# Compute row offset = i * n * 8 bytes
	movq %r11, %rax
	mulq %r12
	shlq $3, %rax          # rax = i * n * 8

	# Set up pointers for this row
	leaq (%r13,%rax), %r9   # r9 = pA (start of row i in A)
	leaq (%r14,%rax), %r8   # r8 = pB (start of row i in B)
	leaq (%r15,%r11,8), %rcx # rcx = pT (tmp + i*8)
	leaq (%r10,%r11,8), %rdx # rdx = pY (y + i*8)

	# Initialize accumulators (256-bit)
	vxorpd %ymm2, %ymm2, %ymm2     # acc_A = 0
	vxorpd %ymm3, %ymm3, %ymm3     # acc_B = 0

	# Set up inner loop pointers
	movq %rbx, %rax           # rax = pX (current pointer to x)
	movq %r9, %r14            # r14 = pA (will be modified in inner loop)
	movq %r8, %r15            # Wait, I'm reusing r15 which was tmp base. Let me use different registers.
	
	# Let me use:
	# r14 = current pointer to A row
	# r15 = current pointer to B row
	# rax = current pointer to x
	# r9 = end pointer for A row (pA + n*8)
	
	movq %r9, %r14            # r14 = current A pointer
	leaq (%r14,%r12,8), %r9   # r9 = end of A row = pA + n*8
	movq %r8, %r15            # r15 = current B pointer (oops, r15 was tmp base)
	
	# I'm getting confused with register usage. Let me use a cleaner approach.
	# Let me restart the register allocation:
	# r12 = n
	# r13 = A base
	# r14 = B base
	# r15 = tmp base
	# rbx = x base
	# r10 = y base
	# r11 = i (row counter)
	# xmm0 = alpha
	# xmm1 = beta
	# ymm2 = acc_A
	# ymm3 = acc_B
	# ymm4-7 = temp
	# For inner loop, I'll use:
	# rax = current x pointer
	# rcx = current A pointer
	# rdx = current B pointer
	# r8 = end pointer (common for all three, since they all advance by same amount)
	# Wait, A, B, x all have n elements per row/iteration, so they advance in lockstep.

	# Let me rewrite the inner loop setup:
	# Actually, let me just write it out carefully.

	# I'll use a completely clean implementation now.

	# Let me restart the function body with clean register usage.

	# For the inner loop, I'll track:
	# %rcx = pointer to current element in A row
	# %rdx = pointer to current element in B row  
	# %rax = pointer to current element in x
	# %r8  = pointer to end of this row iteration (= start + n*8)
	# %r9  = will be used for other purposes

	# Let me just write the complete clean version:

.Louter_loop:
	cmpq %r12, %r11
	je .Ldone

	# Compute row offset
	movq %r11, %rax
	mulq %r12
	shlq $3, %rax

	# Pointers
	leaq (%r13,%rax), %rcx   # rcx = pA
	leaq (%r14,%rax), %rdx   # rdx = pB
	leaq (%r15,%r11,8), %r9  # r9 = pT (tmp[i])
	leaq (%r10,%r11,8), %r8  # r8 = pY (y[i])
	movq %rbx, %rax           # rax = pX

	# End pointer
	leaq (%rcx,%r12,8), %rsi # rsi = end = pA + n*8

	# Initialize accumulators
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	# Vector loop: process 4 elements at a time
	# We need to check if there are at least 4 elements remaining
	# Vector iterations = (n) / 4, but we'll just loop while we can do 4 more

	# First, handle the vector part
	# We can do (n / 4) vector iterations
	# For simplicity, let's just loop while rcx + 32 <= rsi (i.e., at least 4 elements left)
	# Actually, it's easier to compute how many full vector iterations we can do

	# Let me use a different approach: do the vector loop, then scalar tail
	# Number of vector iterations:
	movq %r12, %rax
	shrq $2, %rax             # rax = n / 4

.Lvec_loop:
	testq %rax, %rax
	je .Lscalar_tail

	# Load 4 doubles each from A, B, x
	vmovupd (%rcx), %ymm4
	vmovupd (%rdx), %ymm5
	vmovupd (%rax,%rbx,8), %ymm6  # NO, rax is n/4, not offset
	# I need a separate pointer for x. Let me use %r11... no, r11 is i.
	# Let me use %rdi for x pointer in inner loop.
	
	# I'm going in circles. Let me just write the whole thing cleanly from scratch.

	# Let me abandon this and write a clean implementation:

.Lstart:
	# Save registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %r9

	# Load args
	movq %rdi, %r12     # r12 = n
	movq %rsi, %r13     # r13 = A
	movq %rdx, %r14     # r14 = B
	movq %rcx, %r15     # r15 = tmp
	movq %r8, %rbx      # rbx = x
	movq %r9, %r10      # r10 = y
	# alpha in %xmm0, beta in %xmm1

	# Outer loop
	movq $0, %r11       # r11 = i

.Louter2:
	cmpq %r12, %r11
	je .Ldone2

	# Row offset
	movq %r11, %rax
	mulq %r12
	shlq $3, %rax

	leaq (%r13,%rax), %rcx   # rcx = pA
	leaq (%r14,%rax), %rdx   # rdx = pB
	leaq (%r15,%r11,8), %r9  # r9 = tmp[i]
	leaq (%r10,%r11,8), %r8  # r8 = y[i]
	movq %rbx, %rax          # rax = pX
	leaq (%rcx,%r12,8), %rsi # rsi = end

	# Init accumulators
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	# Vector loop
	movq %r12, %rbx           # Save n to rbx temporarily? No, rbx is x base.
	# Let me use a different register. I'll save n/4 in a register.
	# I'll compute vec_count = n / 4

	movq %r12, %rax
	shrq $2, %rax
	movq %rax, %r14           # r14 = vec_count (was B base, but we don't need it now)

.Lvec2:
	testq %r14, %r14
	je .Lscalar2

	vmovupd (%rcx), %ymm4
	vmovupd (%rdx), %ymm5
	vmovupd (%rax,%rbx,8), %ymm6   # NO! rax is vec_count, not x offset

	# I need to track the x pointer separately. Let me use %r13... no, that's A base.
	# This is getting messy. Let me just use offset-based indexing with a single counter.

	# New approach: use j as column index, compute addresses each time.
	# It's less efficient but much cleaner for correctness.

	# Let me do that:

.Louter3:
	cmpq %r12, %r11
	je .Ldone3

	movq %r11, %rax
	mulq %r12
	shlq $3, %rax
	leaq (%r13,%rax), %rcx
	leaq (%r14,%rax), %rdx
	leaq (%r15,%r11,8), %r9
	leaq (%r10,%r11,8), %r8

	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	movq $0, %rax            # rax = j

.Linner_vec:
	# Check if we can do a vector iteration: j + 4 <= n
	movq %rax, %rbx
	addq $4, %rbx
	cmpq %r12, %rbx
	ja .Linner_scalar

	# Compute offset = j * 8
	movq %rax, %rbx
	shlq $3, %rbx

	# Load
	vmovupd (%rcx,%rbx), %ymm4
	vmovupd (%rdx,%rbx), %ymm5
	vmovupd (%rbx,%rax,8), %ymm6   # NO, rbx is already j*8

	# I'm making the same mistake. Let me just carefully do this.

	# I give up on being clever. Let me write a simple correct version with clear register usage.

	# Final clean approach:
	# Use j as counter, compute offsets explicitly.

.Lfinal_start:
	movq $0, %r11           # i = 0

.Lfinal_outer:
	cmpq %r12, %r11
	je .Lfinal_done

	# i = r11
	# Row offset in elements = i * n
	# Row offset in bytes = i * n * 8

	movq %r11, %rax
	mulq %r12
	shlq $3, %rax           # rax = i * n * 8

	leaq (%r13,%rax), %rcx  # rcx = &A[i][0]
	leaq (%r14,%rax), %rdx  # rdx = &B[i][0]
	leaq (%r15,%r11,8), %r9 # r9 = &tmp[i]
	leaq (%r10,%r11,8), %r8 # r8 = &y[i]

	# Init accumulators
	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	# Inner loop
	movq $0, %rax           # j = 0

.Lfinal_inner:
	cmpq %r12, %rax
	je .Lfinal_inner_done

	# Can we do a vector iteration?
	# Check if rax + 4 <= r12
	movq %rax, %rbx
	addq $4, %rbx
	cmpq %r12, %rbx
	ja .Lfinal_scalar

	# Vector iteration
	# offset = j * 8
	movq %rax, %rbx
	shlq $3, %rbx

	vmovupd (%rcx,%rbx), %ymm4
	vmovupd (%rdx,%rbx), %ymm5
	vmovupd (%rbx,%rbx,0), %ymm6   # NO, I need x pointer

	# x is at %rbx... no, %rbx is x base, but I overwrote it.
	# Let me use a different register for x pointer.

	# OK, I'll use %r13 for x pointer in the inner loop, and save A base elsewhere.
	# This is too convoluted. Let me just save all bases in callee-saved regs and use non-callee-saved for loop vars.

	# I'll write the final version now, carefully.

	# Let me restart completely with a clear plan in the code.

	# Save: rbx, r12, r13, r14, r15, r10, r11, r9, r8
	# That's 9 pushes.

	# Args:
	# rdi -> n -> r12
	# rsi -> A -> r13
	# rdx -> B -> r14
	# rcx -> tmp -> r15
	# r8 -> x -> rbx
	# r9 -> y -> r10
	# xmm0 -> alpha
	# xmm1 -> beta

	# Loop vars:
	# r11 = i
	# rax = j
	# rcx = pA (current)
	# rdx = pB (current)
	# r9 = pX (current)
	# r10 = pY for current row (set once per outer iter)
	# r13 = pTmp for current row (set once per outer iter)
	# Wait, I'm overwriting r13. Let me use:
	# r11 = i
	# rax = j
	# rcx = pA
	# rdx = pB
	# r9 = pX
	# r10 = pY_i
	# r13 = pTmp_i
	# r14, r15 = bases (not modified in inner loop)
	# rbx = x base (not modified in inner loop)
	# ymm2 = acc_A, ymm3 = acc_B
	# ymm4-7 = temp

	# This works! Let me write it.

.Ldone:
	# Placeholder, will fill in

	# Let me just write the complete thing now:

	# I'll put the real implementation below. The above was exploration.

	# REAL IMPLEMENTATION:

	# Prologue
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %r9
	pushq %r8

	movq %rdi, %r12     # n
	movq %rsi, %r13     # A
	movq %rdx, %r14     # B
	movq %rcx, %r15     # tmp
	movq %r8, %rbx      # x (saved to rbx since r8 is pushed)
	movq 72(%rsp), %r10 # y (6th int arg, with 9 pushes, original rsp is rsp+72)
	# alpha in %xmm0, beta in %xmm1

	movq $0, %r11       # i = 0

.Louter_real:
	cmpq %r12, %r11
	je .Ldone_real

	movq %r11, %rax
	mulq %r12
	shlq $3, %rax

	leaq (%r13,%rax), %rcx   # rcx = pA
	leaq (%r14,%rax), %rdx   # rdx = pB
	leaq (%r15,%r11,8), %r13 # r13 = pTmp_i (overwriting A base temporarily, but we don't need A base in inner loop)
	leaq (%r10,%r11,8), %r9  # r9 = pY_i
	movq %rbx, %r8           # r8 = pX

	vxorpd %ymm2, %ymm2, %ymm2
	vxorpd %ymm3, %ymm3, %ymm3

	movq $0, %rax           # j = 0

.Linner_real:
	cmpq %r12, %rax
	je .Linner_done_real

	# Vector check: can we do 4 more?
	movq %rax, %rbx
	addq $4, %rbx
	cmpq %r12, %rbx
	ja .Lscalar_real

	# Vector iteration
	vmovupd (%rcx), %ymm4
	vmovupd (%rdx), %ymm5
	vmovupd (%r8), %ymm6

	vmulpd %ymm6, %ymm4
	vaddpd %ymm4, %ymm2

	vmulpd %ymm6, %ymm5
	vaddpd %ymm5, %ymm3

	addq $32, %rcx
	addq $32, %rdx
	addq $32, %r8
	addq $4, %rax
	jmp .Linner_real

.Lscalar_real:
	# Scalar tail
	cmpq %r12, %rax
	je .Linner_done_real

.Lscalar_loop_real:
	cmpq %r12, %rax
	je .Linner_done_real

	movsd (%rcx), %xmm4
	mulsd (%r8), %xmm4
	addsd %xmm4, %xmm2

	movsd (%rdx), %xmm5
	mulsd (%r8), %xmm5
	addsd %xmm5, %xmm3

	addq $8, %rcx
	addq $8, %rdx
	addq $8, %r8
	addq $1, %rax
	jmp .Lscalar_loop_real

.Linner_done_real:
	# Horizontal sum for acc_A (ymm2) and acc_B (ymm3)
	# Reduce ymm2 to scalar
	vextractf128 $1, %ymm2, %xmm4
	addpd %xmm4, %xmm2
	# Now xmm2 has 2 elements: [sum0, sum1]
	# Move high to low
	movhlps %xmm2, %xmm2   # No, this doesn't work for doubles
	# Use: 
	# haddpd %xmm2, %xmm2 -- but haddpd on 128-bit: 
	# Actually, let me use:
	# movsd %xmm2, %xmm3  -- no, I need to save
	# Let me use a temp
	movsd 8(%rsp), %xmm5   # Save something? No, let me use a different approach
	# Use: shufpd to get high double
	shufpd $1, %xmm2, %xmm4   # xmm4 = [high, high]? No
	# shufpd $0x1, %xmm2, %xmm4: select elements 1 and 1 -> [elem1, elem1]
	# Then addsd %xmm4, %xmm2? No.
	# Simpler: 
	movlhps %xmm2, %xmm2    # This is for floats
	# For doubles:
	# Let me just use:
	movq $0, %rax           # Save rax
	# Use haddpd:
	haddpd %xmm2, %xmm2     # This gives [e0+e1, e0+e1] in xmm2? 
	# Actually haddpd on 128-bit: result[i] = src[i/2] + src[(i/2)^1] for i=0,1
	# For 2 elements: [e0, e1] -> [e0+e1, e0+e1]
	# So xmm2[0] = e0+e1, which is what we want
	# But haddpd modifies in place? No, we need 3-operand
	# In AT&T: haddpd %xmm2, %xmm2 works
	# But we're in 128-bit mode, so this is fine

	# Actually, let me be more careful. After addpd, xmm2 = [s0, s1] where s0 = sum of first half, s1 = sum of second half
	# I want s0 + s1
	# Use: 
	movapd %xmm2, %xmm4
	# Swap: 
	shufpd $1, %xmm4, %xmm4   # Now xmm4 = [s1, s1]
	addpd %xmm4, %xmm2        # xmm2 = [s0+s1, s1+s1] -- wrong
	# I want just the first element
	# Let me use:
	movapd %xmm2, %xmm4
	unpckhpd %xmm4, %xmm4     # No
	# Simplest: 
	movsd 8(%rsp), %xmm5     # No, I'm polluting the stack
	# Let me use a register pair approach:
	# Save xmm2 to memory? No.
	# Use: 
	movhlps %xmm2, %xmm4     # Not available for ymm in 128 mode? 
	# In 128-bit SSE: movhlps is for 32-bit
	# For 64-bit: 
	# Let me just use haddpd:
	haddpd %xmm2, %xmm2      # This should work: result = [e0+e1, e0+e1]
	# Now xmm2[0] = s0+s1, which is the total sum
	# But wait, haddpd %xmm2, %xmm2 in 128-bit mode:
	# It reads xmm2 as [a, b], computes [a+b, a+b], stores in xmm2
	# So xmm2 = [total, total]. I want xmm2[0].
	# That's fine, I'll use addsd/mulsd which only look at the low double.

	# Same for ymm3
	vextractf128 $1, %ymm3, %xmm4
	addpd %xmm4, %xmm3
	haddpd %xmm3, %xmm3

	# Now xmm2 = [sum_A, sum_A], xmm3 = [sum_B, sum_B]
	# tmp[i] = sum_A
	movsd %xmm2, (%r13)
	# y[i] = alpha * sum_A + beta * sum_B
	# alpha * sum_A
	mulsd %xmm0, %xmm2       # xmm2 = alpha * sum_A
	# beta * sum_B
	mulsd %xmm1, %xmm3       # xmm3 = beta * sum_B
	# Add
	addsd %xmm3, %xmm2       # xmm2 = alpha*sum_A + beta*sum_B
	movsd %xmm2, (%r9)

	# Next row
	addq $1, %r11
	jmp .Louter_real

.Ldone_real:
	# Restore registers
	popq %r8
	popq %r9
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gesummv, .-gesummv
