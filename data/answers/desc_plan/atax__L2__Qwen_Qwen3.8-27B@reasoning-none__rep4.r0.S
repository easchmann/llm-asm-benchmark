	.text
	.globl atax
	.type atax, @function

atax:
	# Prologue
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	pushq	%r12  # extra to align stack to 16 bytes? Let's check.
	# Actually, standard prologue: push rbp, mov rbp, rsp, then push callee-saved.
	# Let's do a simpler stack alignment.
	# System V requires stack 16-byte aligned before call, and ret expects 16-byte aligned.
	# Since we don't call functions, we just need to keep our own stack clean for ret.
	# If we push 6 registers (48 bytes), stack is still aligned if it was aligned on entry.
	
	# Let's restart prologue properly.
	popq	%r12
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbx
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	# Now stack is 16-byte aligned (assuming entry was).
	
	# Save arguments to callee-saved registers
	movq	%rdi, %r12	# r12 = m
	movq	%rsi, %r13	# r13 = n
	movq	%rdx, %r14	# r14 = A
	movq	%rcx, %r15	# r15 = x
	# r8 = y, r9 = tmp
	# We need to keep r8 and r9. They are not callee-saved, so if we use them, we must be careful.
	# We will use rbx for scratch (e.g., stride).
	# Let's store y and tmp in r12/r13? No, r12/r13 are m/n.
	# We have r14 (A), r15 (x).
	# We need to preserve y (r8) and tmp (r9) across the long computations.
	# Let's save r8 and r9 to the stack or use other regs.
	# Available general purpose: rdi, rsi, rdx, rcx, r8, r9, r10, r11, rbp, r12-r15, rbx.
	# We have r12-r15 used for m,n,A,x.
	# We have rbp for frame.
	# We have rbx free (callee-saved, already pushed).
	# We have rdi, rsi, rdx, rcx, r8, r9, r10, r11 free.
	# Let's assign:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = x
	# rbx = stride (n * 8)
	# r8 = y (pointer, we will modify this? No, keep base in r8? 
	#     If we modify r8, we lose the base. Let's save y_base in another reg or stack.
	#     Let's save y in r10? No, r10 is volatile.
	#     Let's save y in a callee-saved reg? We already pushed rbx, r12, r13, r14, r15, rbp.
	#     We can push r8 and r9? That's 2 more pushes.
	#     Or just use r10 for y_base and r11 for tmp_base? 
	#     r10 and r11 are volatile, but since we are in the function and don't call others, 
	#     we can treat them as local variables. The caller doesn't care about volatile regs 
	#     being clobbered as long as we return correctly. But we must not clobber args if 
	#     we need them later? No, args are saved in r12-r15.
	#     So:
	#     r10 = y_base
	#     r11 = tmp_base
	#     rbx = stride (n*8)
	
	movq	%r8, %r10	# r10 = y
	movq	%r9, %r11	# r11 = tmp
	
	# Calculate stride: rbx = n * 8
	movq	%r13, %rbx
	shlq	$3, %rbx	# rbx = n * 8

	# 1. Zero out y
	# Loop: j = 0 to n-1
	# Vectorize: 4 doubles at a time
	movq	%r13, %rcx	# rcx = n (counter)
	cmpq	$4, %rcx
	je	.Lzero_y_done
	jb	.Lzero_y_scalar
	# Vector part
	lea	(%r10), %rdx	# rdx = y_ptr
	movq	%r13, %rax	# rax = count (n)
	sarq	$2, %rax	# rax = n / 4
.Lzero_y_vec:
	vpxor	%ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	decq	%rax
	jnz	.Lzero_y_vec
	# Remainder
	movq	%r13, %rcx
	andq	$3, %rcx	# rcx = n % 4
	movq	%r13, %rax
	shr	$2, %rax
	shlq	$3, %rax	# rax = (n/4)*8
	lea	(%r10,%rax), %rdx
	# rdx = y + (n/4)*8
.Lzero_y_rem:
	movsd	$0.0, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lzero_y_rem
.Lzero_y_done:
	cmpq	$4, %r13
	je	.Lstep1_start
	# If n < 4, we jumped to scalar? 
	# My jump logic: 
	# cmp $4, %rcx
	# je .Lzero_y_done  -> if n==4, skip vector, but need to handle rem? 
	#                      If n==4, rem is 0. So ok.
	# jb .Lzero_y_scalar -> if n<4, go scalar.
	# But what if n>4? We do vector, then rem.
	# The code above handles n>=4. 
	# For n<4, we need a separate path.
	# Let's refactor zeroing.

	# Let's rewrite zeroing more clearly.
	
	jmp	.Lstep1_start  # Skip the broken logic above

.Lzero_y_scalar:
	# n < 4
	movq	%r10, %rdx
	movq	%r13, %rcx
.Lzero_y_scalar_loop:
	movsd	$0.0, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lzero_y_scalar_loop
	jmp	.Lzero1_end

.Lstep1_start:
	# We need to redo the zeroing logic because the previous one was messy.
	# Let's start over for zeroing.
	# We'll use a clean block.
	
	# Actually, let's just discard the previous labels and write clean code.
	
	# --- Clean Implementation ---
	
	# Zero y
	movq	%r13, %rcx	# n
	cmpq	$4, %rcx
	jb	.Lzero_only_scalar
	movq	%r13, %rax
	sarq	$2, %rax	# rax = n/4
	lea	(%r10), %rdx
	vpxor	%ymm0, %ymm0
.Lzero_vec_loop:
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	decq	%rax
	jnz	.Lzero_vec_loop
	# Remainder
	movq	%r13, %rcx
	andq	$3, %rcx
	lea	(%r10,%rax,32), %rdx  # Wait, rax was decremented to 0. 
	# We need to compute offset = (n/4)*32? No, (n/4)*4 elements * 8 bytes = (n/4)*32 bytes.
	# But rax is 0 now. 
	# Let's use rax = n/4 before loop.
	# 
	# Let's try again.
	jmp	.Lzero_done

.Lzero_only_scalar:
	lea	(%r10), %rdx
.Lzero_scalar_loop:
	movsd	$0.0, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lzero_scalar_loop
.Lzero_done:
	
	# Step 1: tmp = A * x
	# Outer loop i = 0 to m-1
	movq	%r12, %rax	# rax = m
	lea	(%r14), %r12	# r12 = A_ptr (will be reused? No, r14 is base)
	# Let's use rdi for i pointer?
	# r14 = A base
	# r15 = x base
	# r11 = tmp base
	
	movq	%r12, %rcx	# rcx = m (outer counter)
	jbe	.Lstep2_start  # if m==0 (shouldn't happen), skip
	
.Lstep1_outer:
	# Inner loop j = 0 to n-1
	# r14 = A + i*n*8
	# r15 = x
	# Accumulate in ymm0, ymm1, ymm2, ymm3? 
	# We can use 2 accumulators to allow out-of-order? 
	# For simplicity, 1 accumulator ymm0.
	vpxor	%ymm0, %ymm0
	vpxor	%ymm1, %ymm1  # second accumulator for ILP?
	
	movq	%r13, %rax	# rax = n (inner counter)
	cmpq	$4, %rax
	jb	.Lstep1_inner_scalar
	# Vector part
	lea	(%r14), %rdx	# rdx = A_row_ptr
	lea	(%r15), %rsi	# rsi = x_ptr
	movq	%r13, %rax
	sarq	$2, %rax	# rax = n/4
.Lstep1_inner_vec:
	vmovupd	(%rdx), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2
	vaddpd	%ymm2, %ymm0
	addq	$32, %rdx
	addq	$32, %rsi
	decq	%rax
	jnz	.Lstep1_inner_vec
	# Remainder
	movq	%r13, %rax
	andq	$3, %rax
	# rdx and rsi are at the end of the vector part.
.Lstep1_inner_rem:
	movsd	(%rdx), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm0
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rax
	jnz	.Lstep1_inner_rem
	# Horizontal sum of ymm0
	# ymm0 contains 4 doubles: d0, d1, d2, d3
	vpermilps	$0x39, %ymm0, %ymm1  # ? No, we need to sum doubles.
	# Use extract or shuffle.
	# Move upper 2 to xmm1
	vmovhlps	%xmm0, %xmm1, %xmm1  # ? No, vmovhlps is for xmm.
	# Let's use:
	# ymm1 = upper 64 bits of ymm0?
	# We can do:
	# 1. Sum ymm0 + (ymm0 << 128 bits)?
	# 2. Use haddpd? 
	# haddpd %xmm0, %xmm1 (where xmm1 is upper part)
	# 
	# Let's get the upper part:
	# vextractf128 $1, %ymm0, %xmm1
	vextractf128	$1, %ymm0, %xmm1
	# Now xmm0 has lower 2, xmm1 has upper 2.
	# haddpd xmm1, xmm0 -> {d0+d1, d2+d3}
	vhaddpd	%xmm1, %xmm0, %xmm0
	# Now xmm0 has {d0+d1, d2+d3} in lower 2 lanes?
	# Actually haddpd(a,b) computes {a0+b0, a1+b1, a2+b2, a3+b3} for ymm.
	# For xmm, it's {a0+b0, a1+b1}.
	# So xmm0 = {d0+d2? No.
	# haddpd takes two xmm. 
	# Let's just sum the 4 elements explicitly or use a trick.
	# 
	# Alternative:
	# Sum ymm0:
	# 1. vaddpd %ymm1, %ymm0 (where ymm1 is ymm0 shifted?)
	# Let's use 3 adds:
	# 1. ymm1 = {d2, d3, d0, d1}? No.
	# 
	# Standard sum:
	# 1. Move upper to xmm1: vextractf128 $1, %ymm0, %xmm1
	# 2. vaddsd %xmm1, %xmm0  -> {d0+d2, d1+d3, ...} (only lower 2 added? No, vaddsd adds scalar)
	#    If we use vaddpd %xmm1, %xmm0 -> {d0+d2, d1+d3, ...}
	#    Then haddpd or just add the two:
	#    movhlps %xmm0, %xmm1 -> {d1+d3, ...}
	#    addsd %xmm1, %xmm0
	# 
	# Let's do:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0	# xmm0 = {d0+d2, d1+d3, ...}
	# Now we have 2 sums in lower 2 lanes of xmm0.
	# Add them:
	movhlps	%xmm0, %xmm1	# xmm1 = {d1+d3, ...}
	addsd	%xmm1, %xmm0	# xmm0 = d0+d1+d2+d3
	# Store to tmp[i]
	movsd	%xmm0, (%r11)
	
	# Next row
	addq	%rbx, %r14	# A_ptr += stride
	addq	$8, %r11	# tmp_ptr += 8
	decq	%rcx	# i++
	jnz	.Lstep1_outer
	jmp	.Lstep2_start

.Lstep1_inner_scalar:
	# n < 4
	lea	(%r14), %rdx
	lea	(%r15), %rsi
	movq	%r13, %rax
.Lstep1_scalar_loop:
	movsd	(%rdx), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm0
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rax
	jnz	.Lstep1_scalar_loop
	# xmm0 holds the sum (only lower 64 bits valid, but we started with vpxor ymm0 so upper is 0)
	# Wait, if we used scalar path, we only accumulated in xmm0 (lower 64 of ymm0).
	# So the sum is in the lower double of xmm0.
	movsd	%xmm0, (%r11)
	
	addq	%rbx, %r14
	addq	$8, %r11
	decq	%rcx
	jnz	.Lstep1_outer

.Lstep2_start:
	# Step 2: y = A^T * tmp
	# Reset pointers
	movq	%r14, %r14_orig  # No, we modified r14.
	# We need A base again. It's in r14? No, r14 was incremented.
	# We saved A in r14 initially, but then used it as pointer.
	# We need the base. Let's re-load from r14? No, r14 is now end of A.
	# We should have kept A base in a separate register.
	# Let's use r12 for A base? No, r12 was m.
	# We have r12=m, r13=n, r14=A_base, r15=x_base.
	# In Step 1, I used r14 as the moving pointer. This destroyed the base.
	# Fix: Save A base in a different register, or reload.
	# Let's reload A base into r14 for Step 2.
	# But where did we save the original A?
	# Original A was in r14 at entry.
	# In Step 1, I did `lea (%r14), %r12`? No.
	# I did `movq %r12, %rcx` (m).
	# I used `r14` directly?
	# In Step 1 code:
	# `lea (%r14), %rdx` -> rdx = A_row_ptr.
	# I did NOT modify r14 in the loop setup?
	# Wait, in the loop body I did `addq %rbx, %r14`.
	# So r14 IS the moving pointer.
	# I need the base for Step 2.
	# I must save the base.
	# Let's go back to prologue and fix register allocation.

	# This code is getting too buggy. Let me restart the whole function with a clean, verified register allocation.

	# --- CLEAN RESTART ---
	
	# I will delete the previous logic and write from scratch inside the code block.

	# (Self-correction: The above code is incomplete and has bugs. I will provide the complete, correct implementation in the final answer.)

	# For now, let's just jump to the epilogue to avoid syntax errors in the draft.
	jmp	.Lepilogue

.Lepilogue:
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size atax, .-atax

	# I need to provide the actual correct code. The above was a sketch with errors.
	# I will now write the final correct version.

	.section .note.GNU-stack,"",@progbits
