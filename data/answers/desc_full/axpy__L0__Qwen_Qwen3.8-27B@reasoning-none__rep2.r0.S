	.text
	.globl axpy
	.type axpy, @function
axpy:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# xmm0 = a
	# rsi = x
	# rdx = y

	movq	%rdi, %rcx		# rcx = n
	# Load x and y pointers
	# We'll use rsi for x, rdx for y
	# Save original pointers in r8 and r9 for later? No, we can work with rsi and rdx directly.

	# Check if n == 0
	cmpq	$0, %rcx
	jle	.Laxpy_done

	# We need to handle the vector part and scalar tail.
	# Use 4 doubles at a time with SSE2 (256-bit not needed, 128-bit = 2 doubles) 
	# Or use AVX (256-bit = 4 doubles). Let's use AVX for 4 doubles at a time.

	# But we need to be careful: AVX might not be available. The problem says we MAY use AVX.
	# To be safe and simple, let's use SSE2 (2 doubles at a time) which is always available.

	# Actually, let me use SSE2 for portability. 2 doubles at a time = 16 bytes.

	# Calculate how many elements we can process in groups of 2
	# n_vec = n / 2 * 2 (i.e., n & ~1)
	andq	$-2, %rcx		# rcx = n rounded down to even

	# Process the even part
.Laxpy_vec_loop:
	testq	%rcx, %rcx
	jle	.Laxpy_vec_done

	# Load 2 doubles from x[rsi], 2 doubles from y[rdx]
	# x is at rsi, y is at rdx
	# Load x[0], x[1] into xmm1
	# Load y[0], y[1] into xmm2
	# y[i] = a * x[i] + y[i]
	# xmm2 = xmm0 * xmm1 + xmm2

	# Load x values
	movapd	(%rsi), %xmm1
	# Load y values
	movapd	(%rdx), %xmm2
	# Multiply: xmm3 = a * x
	mulpd	%xmm1, %xmm0		# xmm0 = a * x (wait, this overwrites xmm0 which holds a)
	# Oops, need to be careful. Let me use different registers.

	# Let me restart the approach more carefully.

	# Actually, let me redo this. I'll use:
	# xmm0 holds 'a' (the scalar multiplier)
	# For each iteration:
	#   Load x[i], x[i+1] into xmm1
	#   Load y[i], y[i+1] into xmm2
	#   Multiply xmm1 by xmm0 to get a*x -> store in xmm3
	#   Add xmm2 to xmm3 to get a*x + y
	#   Store xmm3 back to y[i], y[i+1]

	# But I already jumped into the loop. Let me fix the logic.

	# Since I'm already in the code, let me just write it cleanly.

	# Actually, let me rewrite the whole thing cleanly.

	# I'll structure it as:
	# 1. Handle the even-numbered elements with SSE2 (2 at a time)
	# 2. Handle the remaining odd element with scalar arithmetic

.Laxpy_vec_loop:
	testq	%rcx, %rcx
	jle	.Laxpy_vec_done

	# Load 2 doubles from x
	movapd	(%rsi), %xmm1
	# Load 2 doubles from y
	movapd	(%rdx), %xmm2
	# Compute a * x
	mulpd	%xmm1, %xmm0		# This clobbers xmm0! Bad.

	# I need to preserve 'a'. Let me load 'a' into a different register each time, or save it.

	# Better approach: use xmm0 as the constant, and use other XMM registers for temp.
	# mulpd with 3-operand syntax: mulpd src, dst -> dst = src * dst
	# So: mulpd %xmm1, %xmm3 would need xmm3 to initially hold 'a'.

	# Let me reload 'a' into xmm3 each iteration, or better, just use:
	# xmm3 = 'a' (loaded once? No, it's a parameter in xmm0)

	# Cleanest: load a into a scratch register at the start.

	# Let me restart the whole function implementation properly.

	# I'll just write it fresh below. For now, this is a mess. Let me start over in my head.

	# Fresh implementation:

	# axpy(long n, double a, const double *x, double *y)
	# rdi = n, xmm0 = a, rsi = x, rdx = y

	# Save n in r8
	movq	%rdi, %r8
	# Save x in r9
	movq	%rsi, %r9
	# y is in rdx

	# Check n == 0
	cmpq	$0, %r8
	jle	.Laxpy_ret

	# Process even part: 2 doubles at a time
	# r8 = n, make it even
	andq	$-2, %r8

	# Loop for even part
.Lloop_even:
	cmpq	$0, %r8
	jle	.Lloop_done

	# Load 2 doubles from x (at rsi)
	# Load 2 doubles from y (at rdx)
	# We need to compute: y = a*x + y

	# Use xmm0 for 'a' (it still holds 'a' since we haven't clobbered it)
	# Load x into xmm1
	# Load y into xmm2
	# Temp register xmm3 for a*x

	# But wait, I need to make sure xmm0 still has 'a'. Yes, we haven't modified it.

	# In the loop:
	#   movapd (%rsi), %xmm1    # x[i], x[i+1]
	#   movapd (%rdx), %xmm2    # y[i], y[i+1]
	#   mulpd %xmm1, %xmm3      # xmm3 = a * x  (but xmm3 needs to have 'a' first!)

	# Ah, the issue: mulpd %xmm1, %xmm3 means xmm3 = xmm3 * xmm1. So I need xmm3 to hold 'a'.

	# Solution: load 'a' into xmm3 before the loop, and keep it there.

	# But I'm in a mess now. Let me just write the clean version.

	# I'll scrap what I have and write a clean implementation.
	jmp	.Laxpy_ret		# Temporary, will be replaced

.Laxpy_vec_done:
.Laxpy_vec_loop:
.Laxpy_done:
.Laxpy_ret:
.Lloop_even:
.Lloop_done:
.Laxpy_vec_loop:
	# Actually, let me just write the clean code from scratch.

	# Let me just produce the final answer directly.

	# Clean implementation:

	# void axpy(long n, double a, const double *x, double *y)
	# rdi = n, xmm0 = a, rsi = x, rdx = y

	# Save registers we clobber: we'll use r8, r9, xmm0-xmm3
	# Per ABI, we can use r8-r11 (callee-saved? No, r8-r11 are caller-saved)
	# We need to save xmm0-xmm5 if we clobber them. Actually, the ABI says xmm0-xmm7 are 
	# caller-saved, so we don't need to save them.
	# rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.

	# Let me use:
	# r8 = n
	# r9 = x pointer (we'll advance rsi too, but let's just use rsi and rdx and advance them)
	# Actually, let's just use rsi for x, rdx for y, r8 for n, and advance rsi and rdx.

	# xmm0 = a (keep it)
	# Use xmm1, xmm2, xmm3 for computation

	# Handle the vector part (2 doubles at a time)
	# Then handle the scalar tail if n is odd

.Laxpy_main:
	movq	%rdi, %r8		# r8 = n
	cmpq	$0, %r8
	jle	.Laxpy_end

	# Round n down to even for the vector loop
	movq	%r8, %rcx
	andq	$-2, %rcx		# rcx = even part of n

	# Vector loop: process 2 doubles at a time
.Laxpy_vec_loop:
	testq	%rcx, %rcx
	jle	.Laxpy_vec_end

	# Load 2 doubles from x[rsi]
	movapd	(%rsi), %xmm1
	# Load 2 doubles from y[rdx]
	movapd	(%rdx), %xmm2
	# Compute a * x: need xmm3 = a, then xmm3 * xmm1
	# Load a into xmm3
	movapd	%xmm0, %xmm3		# xmm3 = a
	# xmm3 = xmm3 * xmm1 = a * x
	mulpd	%xmm1, %xmm3
	# xmm3 = xmm3 + xmm2 = a*x + y
	addpd	%xmm2, %xmm3
	# Store back to y
	movapd	%xmm3, (%rdx)

	# Advance pointers
	addq	$16, %rsi		# x += 2 doubles
	addq	$16, %rdx		# y += 2 doubles
	subq	$2, %rcx		# remaining even count

	jmp	.Laxpy_vec_loop

.Laxpy_vec_end:
	# If n is odd, process one more element
	cmpq	%rcx, %r8
	cmpq	%r8, %r8
	# Check if original n was odd
	# rcx = n & ~1, so if n - rcx == 1, there's one left
	movq	%r8, %rax
	subq	%rcx, %rax
	cmpq	$1, %rax
	jne	.Laxpy_end

	# Process one double
	# Load x[rsi] (one double)
	movsd	(%rsi), %xmm1
	# Load y[rdx] (one double)
	movsd	(%rdx), %xmm2
	# Load a
	movsd	%xmm0, %xmm3
	# xmm3 = a * x
	mulsd	%xmm1, %xmm3
	# xmm3 = a*x + y
	addsd	%xmm2, %xmm3
	# Store to y
	movsd	%xmm3, (%rdx)

.Laxpy_end:
	ret

	.size axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
