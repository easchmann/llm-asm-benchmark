	.text
	.globl gemver
	.type gemver, @function

# Function: gemver
# Arguments (System V AMD64):
#   %rdi: n
#   %rsi: alpha
#   %rdx: beta
#   %rcx: A
#   %r8: u1
#   %r9: v1
#   %r10: u2
#   %r11: v2
#   [rsp+8]: w
#   [rsp+16]: x
#   [rsp+24]: y
#   [rsp+32]: z
#
# Operations:
# 1. A = A + u1*v1^T + u2*v2^T
# 2. x = x + beta*A^T*y + z
# 3. w = w + alpha*A*x

# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp
	subq $16, %rsp		# alignment padding

	# Load stack arguments
	movq (%rdi), %rdi		# No, wait - %rdi is n already
	# Let me re-think. In System V:
	# %rdi = n
	# %rsi = alpha (but this is a double, so it should be in xmm0)
	# Actually, for x86-64 System V, floating point args go in XMM registers.
	
	# Wait, I need to reconsider the argument passing.
	# For x86-64 System V ABI:
	# Integer arguments: %rdi, %rsi, %rdx, %rcx, %r8, %r9
	# Float arguments: %xmm0, %xmm1, %xmm2, ...
	# Mixed: integer in GP regs, float in XMM regs, in order.
	
	# So the actual mapping is:
	# n: %rdi (integer)
	# alpha: %xmm0 (double)
	# beta: %xmm1 (double)
	# A: %rsi (pointer)
	# u1: %rdx (pointer)
	# v1: %rcx (pointer)
	# u2: %r8 (pointer)
	# v2: %r9 (pointer)
	# w: [rsp+8] (stack)
	# x: [rsp+16] (stack)
	# y: [rsp+24] (stack)
	# z: [rsp+32] (stack)
	
	# Let me restart with correct register assignment.
	
	# I'll re-do this properly below.
	# First, let me pop and start over cleanly.

	# Actually, let me just write the whole thing from scratch in the correct way.

	# Pop the pushes back for now, I'll restructure.
	addq $16, %rsp
	leave
	ret

# Let me rewrite properly:

	.text
	.globl gemver
	.type gemver, @function
gemver:
	# System V AMD64 calling convention:
	# n:       %rdi  (int64)
	# alpha:   %xmm0 (double)
	# beta:    %xmm1 (double)
	# A:       %rsi  (ptr)
	# u1:      %rdx  (ptr)
	# v1:      %rcx  (ptr)
	# u2:      %r8   (ptr)
	# v2:      %r9   (ptr)
	# w:       [rsp+8]   (ptr)
	# x:       [rsp+16]  (ptr)
	# y:       [rsp+24]  (ptr)
	# z:       [rsp+32]  (ptr)
	
	# Prologue
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	movq %rsp, %rbp
	subq $32, %rsp
	
	# Save stack args to registers
	movq 8(%rbp), %r11		# w pointer
	movq 16(%rbp), %r12		# x pointer
	movq 24(%rbp), %r13		# y pointer
	movq 32(%rbp), %r14		# z pointer
	
	# Save alpha and beta
	movsd (%rsp), %xmm2		# Wait, I need a clean stack frame
	# Let me use a different approach - allocate space and save properly

	# Actually, let me just use the stack properly
	# After subq $32, %rsp, I have 32 bytes of space
	# Let me store alpha and beta there
	movsd %xmm0, 0(%rsp)	# alpha
	movsd %xmm1, 8(%rsp)	# beta
	
	# Now:
	# %rdi = n
	# %rsi = A
	# %rdx = u1
	# %rcx = v1
	# %r8 = u2
	# %r9 = v2
	# %r11 = w
	# %r12 = x
	# %r13 = y
	# %r14 = z
	# 0(%rsp) = alpha
	# 8(%rsp) = beta

	# ============================================================
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# For each row i of A: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	
	# We'll iterate over rows i = 0 to n-1
	# For each row, iterate over columns j = 0 to n-1
	
	movq %rdi, %r15		# r15 = n
	movq $0, %r10		# r10 = row index i

.Lrow_loop_start:
	cmpq $0, %r15
	jle .Lstep1_done
	
	# i = %r10
	# Load u1[i] and u2[i]
	leaq (%rdx,%r10,8), %rax		# &u1[i]
	leaq (%r8,%r10,8), %rbx		# &u2[i]
	movsd (%rax), %xmm3			# u1[i]
	movsd (%rbx), %xmm4			# u2[i]
	
	# Pointers for A row i, v1, v2
	movq %rsi, %rax
	leaq (%rax,%r10,8), %rax		# &A[i*n + 0] - wait, need to multiply by n
	# A[i*n + j], so offset is i*n + j
	# Let me compute: base_A_row = A + i*n
	movq %rdi, %rax
	imulq %r10, %rax			# i * n
	addq %rsi, %rax			# &A[i*n]
	
	movq %rcx, %rbx			# v1
	movq %r9, %rbx			# v2 - wait, conflict
	# Let me use different registers
	movq %rcx, %rbx			# v1 pointer
	movq %r9, %r10			# No, r10 is row index!
	
	# I'm getting confused with register usage. Let me be more careful.
	# Let me save n separately and use a cleaner set of registers.
	
	# Actually, I realize I'm making this too complicated with register conflicts.
	# Let me restart with a cleaner register allocation.
	
	# For now, let me just continue and fix register issues.
	# I'll use:
	# %rax, %rbx, %rcx, %rdx, %r8-r15 for temporaries
	# But %rcx = v1, %r9 = v2, %rdx = u1, %r8 = u2, %rsi = A
	# %r10 = row index, %r11 = w, %r12 = x, %r13 = y, %r14 = z
	# %r15 = n
	
	# For inner loop:
	# %rax = current position in A row
	# %rbx = current position in v1
	# %rcx is v1 base... conflict. Let me save v1 and v2 base to rbp-relative or use other regs.
	
	# Let me store v1 and v2 bases in memory since I need them for the whole function.
	# Or better, let me use r10 for the inner column index and save row index elsewhere.
	
	# OK let me restart the function body more carefully.
	
	leave
	ret

# OK I clearly need to be much more systematic. Let me write the complete function from scratch with careful register allocation.

	.text
	.globl gemver
	.type gemver, @function

# gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
# n: %rdi, alpha: %xmm0, beta: %xmm1, A: %rsi, u1: %rdx, v1: %rcx, u2: %r8, v2: %r9
# w: [rsp+8], x: [rsp+16], y: [rsp+24], z: [rsp+32]

gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	movq	%rsp, %rbp
	subq	$16, %rsp

	# Save n
	movq	%rdi, %r10		# r10 = n
	
	# Save pointers from stack
	movq	8(%rbp), %r11		# r11 = w
	movq	16(%rbp), %r12		# r12 = x
	movq	24(%rbp), %r13		# r13 = y
	movq	32(%rbp), %r14		# r14 = z
	
	# Save alpha and beta
	movsd	%xmm0, -8(%rbp)		# Wait, rbp points to saved rbp... 
	# Let me just use a local area
	movsd	%xmm0, (%rsp)		# alpha at rsp
	movsd	%xmm1, 8(%rsp)		# beta at rsp+8

	# Registers:
	# r10 = n
	# r11 = w, r12 = x, r13 = y, r14 = z
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# rsp, rsp+8 = alpha, beta
	# Available for temps: rax, rbx, rcx, rdx, r8, r9, rsi, rdi, r15
	# But rcx, rdx, r8, r9, rsi hold v1, u1, u2, v2, A which we need throughout.
	# rdi = n originally, but I saved n to r10. So rdi is free.

	# ============================================================
	# Step 1: A += u1*v1^T + u2*v2^T
	# For i in 0..n-1:
	#   For j in 0..n-1:
	#     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	
	movq	$0, %r15			# r15 = i (row)
	
.Lstep1_outer:
	cmpq	%r10, %r15		# i < n?
	jge	.Lstep1_done
	
	# i = r15
	# Compute u1[i] and u2[i]
	leaq	(%rdx,%r15,8), %rax		# &u1[i]
	leaq	(%r8,%r15,8), %rbx		# &u2[i]
	movsd	(%rax), %xmm5		# u1[i]
	movsd	(%rbx), %xmm6		# u2[i]
	
	# Compute pointer to A[i*n]
	movq	%r10, %rax		# n
	imulq	%r15, %rax		# i*n
	addq	%rsi, %rax		# &A[i*n]
	
	# Inner loop: j = 0..n-1
	movq	$0, %rdi			# rdi = j
	movq	%rax, %rbx		# rbx = &A[i*n] (current A element)
	movq	%rcx, %rax		# rax = v1 (current v1 element)
	movq	%r9, %rcx		# Wait, rcx = v1. Conflict!
	
	# I need v1 and v2 base pointers. Let me save them to memory or use rbp-relative.
	# Actually, let me just save v1 and v2 to stack.
	
	# Hmm, this is getting messy. Let me save all pointer args to the stack frame.
	# Let me restructure.
	
	leave
	ret

# You know what, let me just write it cleanly with a proper stack frame and saved values.

	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Push callee-saved
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	movq	%rsp, %rbp
	subq	$64, %rsp			# 64 bytes for locals

	# Save all arguments to stack for easy access
	movq	%rdi, 0(%rbp)		# n
	movsd	%xmm0, 8(%rbp)		# alpha
	movsd	%xmm1, 16(%rbp)		# beta
	movq	%rsi, 24(%rbp)		# A
	movq	%rdx, 32(%rbp)		# u1
	movq	%rcx, 40(%rbp)		# v1
	movq	%r8,  48(%rbp)		# u2
	movq	%r9,  56(%rbp)		# v2
	# Stack args (from original rsp before frame)
	movq	16(%rbp), %rax		# w (was at old_rsp+8, now at rbp+16? No...)
	# Actually, after push sequence and movq %rsp,%rbp, the original args are:
	# w at [rbp+16], x at [rbp+24], y at [rbp+32], z at [rbp+40]
	# Wait, I have 8 pushes + subq 64. Let me count.
	# Original: rbp_old at [rsp]
	# After push %rbp: [rsp] = rbp_old
	# After push %rbx: [rsp+8] = rbp_old... no.
	# Let me just say: after setting up frame, the stack arguments are at:
	# [rbp + 8*number_of_pushes + original_offset]
	# I pushed 8 registers, so they're at rbp+8 through rbp+64.
	# Then subq $64, %rsp.
	# The original stack args were at original_rsp + 8, 16, 24, 32.
	# original_rsp = rbp - 8 (because I pushed rbp and then movq %rsp,%rbp)
	# Wait no: push %rbp makes rsp = old_rsp - 8. Then movq %rsp,%rbp means rbp = old_rsp - 8.
	# Then I push 7 more regs: rsp = old_rsp - 8 - 56 = old_rsp - 64. rbp = old_rsp - 8.
	# Then subq $64: rsp = old_rsp - 128.
	# So original_rsp = rbp + 8.
	# w at [original_rsp + 8] = [rbp + 16]
	# x at [original_rsp + 16] = [rbp + 24]
	# y at [original_rsp + 24] = [rbp + 32]
	# z at [original_rsp + 32] = [rbp + 40]
	
	movq	16(%rbp), 64(%rbp)		# w
	movq	24(%rbp), 72(%rbp)		# x
	movq	32(%rbp), 80(%rbp)		# y
	movq	40(%rbp), 88(%rbp)		# z
	# Wait, but I only allocated 64 bytes below rbp. These are above rbp.
	# That's fine, they're in the saved area. But I'm overwriting my saved regs?
	# No, the pushed regs are at [rbp+0] through [rbp+56] (8 regs * 8 bytes).
	# Wait, I pushed 8 regs AFTER rbp. So:
	# [rbp+0] = saved rbp
	# [rbp+8] = saved rbx
	# [rbp+16] = saved r12
	# [rbp+24] = saved r13
	# [rbp+32] = saved r14
	# [rbp+40] = saved r15
	# [rbp+48] = saved r11
	# [rbp+56] = saved r10
	# [rbp+64] = w (first stack arg)
	# [rbp+72] = x
	# [rbp+80] = y
	# [rbp+88] = z
	
	# OK so I should NOT overwrite those. Let me just reference them directly.
	
	# Let me use a different local area. I'll use offsets from rsp for locals.
	# rsp is at rbp - 64 (after subq $64).
	# I'll store values at negative offsets from rbp for clarity, but that overlaps.
	# Let me just use positive offsets from rsp.
	
	# Actually, this is getting way too complex for manual stack management.
	# Let me simplify: I'll just re-read from the stack when needed, or 
	# load into registers at the start and save to dedicated local slots.
	
	# Let me define local slots at:
	# 0(%rsp) = n
	# 8(%rsp) = alpha (as double)
	# 16(%rsp) = beta
	# 24(%rsp) = A
	# 32(%rsp) = u1
	# 40(%rsp) = v1
	# 48(%rsp) = u2
	# 56(%rsp) = v2
	# 64(%rsp) would be w but that's above rbp... 
	# Let me just allocate more space.
	
	# You know what, let me just load everything into registers at the start
	# and be very careful about which registers I clobber.
	
	# Final register allocation:
	# rax, rbx, rdx, rdi, rsi, rbp: temps / rbp is frame
	# r10 = n
	# r11 = w_ptr
	# r12 = x_ptr  
	# r13 = y_ptr
	# r14 = z_ptr
	# r15 = A_ptr
	# r8 = u1_ptr
	# r9 = v2_ptr  (I'll swap from v1)
	# rcx = u2_ptr
	# rdx = v1_ptr
	# rsi = ??? need one more pointer... 
	# I have: A, u1, v1, u2, v2, w, x, y, z = 9 pointers
	# Available GP regs (callee-saved + caller-saved not used for args):
	# rax, rbx, rdx, rdi, rsi, r10, r11, r12, r13, r14, r15 = 11 regs
	# I need 9 pointers + n + a couple temps. Should be fine.
	
	# Let me just do:
	# r10 = n
	# r11 = A
	# r12 = u1
	# r13 = v1
	# r14 = u2
	# r15 = v2
	# rax = w (I'll load when needed)
	# rbx = x (I'll load when needed)
	# rdx = y (I'll load when needed)
	# rdi = z (I'll load when needed)
	# rsi = temp
	# rcx = temp
	# r8, r9 = temps
	
	# This should work. Let me just write it.

	# Load n
	movq	%rdi, %r10
	# Load pointers
	movq	%rsi, %r11		# A
	movq	%rdx, %r12		# u1
	movq	%rcx, %r13		# v1
	movq	%r8,  %r14		# u2
	movq	%r9,  %r15		# v2
	# Stack args
	movq	16(%rbp), %rax		# w
	movq	24(%rbp), %rbx		# x
	movq	32(%rbp), %rdx		# y
	movq	40(%rbp), %rdi		# z
	# Save alpha, beta to stack
	movsd	%xmm0, 0(%rsp)		# alpha
	movsd	%xmm1, 8(%rsp)		# beta

	# ============================================================
	# STEP 1: A = A + u1*v1^T + u2*v2^T
	# For i in 0..n-1:
	#   u1i = u1[i], u2i = u2[i]
	#   For j in 0..n-1:
	#     A[i*n+j] += u1i*v1[j] + u2i*v2[j]
	# ============================================================
	
	movq	$0, %r8			# r8 = i
.Lstep1_outer:
	cmpq	%r10, %r8		# i < n?
	jge	.Lstep1_done
	
	# Load u1[i] and u2[i]
	leaq	(%r12,%r8,8), %rsi		# &u1[i]
	leaq	(%r14,%r8,8), %rcx		# &u2[i]
	movsd	(%rsi), %xmm5		# u1[i]
	movsd	(%rcx), %xmm6		# u2[i]
	
	# A[i*n] pointer
	movq	%r10, %rax		# n
	imulq	%r8, %rax		# i*n
	addq	%r11, %rax		# &A[i*n]
	
	# Inner loop
	movq	$0, %r9			# r9 = j
.Lstep1_inner:
	cmpq	%r10, %r9		# j < n?
	jge	.Lstep1_inner_done
	
	# Load v1[j] and v2[j]
	leaq	(%r13,%r9,8), %rsi		# &v1[j]
	leaq	(%r15,%r9,8), %rcx		# &v2[j]
	movsd	(%rsi), %xmm3		# v1[j]
	movsd	(%rcx), %xmm4		# v2[j]
	
	# Compute u1[i]*v1[j] + u2[i]*v2[j]
	mulsd	%xmm5, %xmm3		# xmm3 = u1[i]*v1[j]
	mulsd	%xmm6, %xmm4		# xmm4 = u2[i]*v2[j]
	addsd	%xmm4, %xmm3		# xmm3 = u1[i]*v1[j] + u2[i]*v2[j]
	
	# Add to A[i*n+j]
	addq	%r9, %rax		# rax = &A[i*n] + j
	addsd	%xmm3, (%rax)		# A[i*n+j] += ...
	
	incq	%r9
	jmp	.Lstep1_inner
.Lstep1_inner_done:
	
	incq	%r8
	jmp	.Lstep1_outer
.Lstep1_done:

	# ============================================================
	# STEP 2: x = x + beta*A^T*y + z
	# x[i] += beta * (sum_j A[j,i]*y[j]) + z[i]
	# ============================================================
	
	movsd	8(%rsp), %xmm7		# beta
	movq	$0, %r8			# i
.Lstep2_outer:
	cmpq	%r10, %r8		# i < n?
	jge	.Lstep2_done
	
	# Compute A^T * y for index i: sum over j of A[j*n+i] * y[j]
	movq	$0, %r9			# j
	movsd	$0.0, %xmm0		# accumulator = 0
.Lstep2_inner:
	cmpq	%r10, %r9		# j < n?
	jge	.Lstep2_inner_done
	
	# A[j*n+i]
	movq	%r10, %rax		# n
	imulq	%r9, %rax		# j*n
	addq	%r8, %rax		# j*n+i
	addq	%r11, %rax		# &A[j*n+i]
	
	# y[j]
	leaq	(%rdx,%r9,8), %rsi		# &y[j]
	
	# product
	movsd	(%rax), %xmm1		# A[j*n+i]
	movsd	(%rsi), %xmm2		# y[j]
	mulsd	%xmm1, %xmm2		# A[j*n+i] * y[j]
	addsd	%xmm2, %xmm0		# accumulate
	
	incq	%r9
	jmp	.Lstep2_inner
.Lstep2_inner_done:
	
	# x[i] += beta * acc + z[i]
	mulsd	%xmm7, %xmm0		# beta * acc
	leaq	(%rbx,%r8,8), %rax		# &x[i]
	leaq	(%rdi,%r8,8), %rsi		# &z[i]
	movsd	(%rax), %xmm1		# x[i]
	movsd	(%rsi), %xmm2		# z[i]
	addsd	%xmm0, %xmm1		# x[i] + beta*acc
	addsd	%xmm2, %xmm1		# + z[i]
	movsd	%xmm1, (%rax)		# x[i] = ...
	
	incq	%r8
	jmp	.Lstep2_outer
.Lstep2_done:

	# ============================================================
	# STEP 3: w = w + alpha*A*x
	# w[i] += alpha * (sum_j A[i*n+j]*x[j])
	# ============================================================
	
	movsd	0(%rsp), %xmm7		# alpha
	movq	$0, %r8			# i
.Lstep3_outer:
	cmpq	%r10, %r8		# i < n?
	jge	.Lstep3_done
	
	# Compute A*x for index i: sum over j of A[i*n+j]*x[j]
	movq	%r10, %rax
	imulq	%r8, %rax		# i*n
	addq	%r11, %rax		# &A[i*n]
	
	movq	$0, %r9			# j
	movsd	$0.0, %xmm0		# accumulator = 0
.Lstep3_inner:
	cmpq	%r10, %r9		# j < n?
	jge	.Lstep3_inner_done
	
	# A[i*n+j] is at rax + j
	leaq	(%rbx,%r9,8), %rsi		# &x[j]
	
	movsd	(%rax), %xmm1		# A[i*n+j]
	movsd	(%rsi), %xmm2		# x[j]
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	
	incq	%r9
	addq	$8, %rax		# advance A pointer
	jmp	.Lstep3_inner
.Lstep3_inner_done:
	
	# w[i] += alpha * acc
	mulsd	%xmm7, %xmm0		# alpha * acc
	leaq	(%rax,%r8,8), %rsi		# Wait, rax was advanced. Let me fix.
	
	# Actually I should compute w[i] properly
	leaq	(%r11... no, w is in %rax... wait no.
	# w pointer was in %rax earlier but I clobbered it. Let me reload.
	movq	16(%rbp), %rsi		# w pointer
	leaq	(%rsi,%r8,8), %rax		# &w[i]
	
	movsd	(%rax), %xmm1		# w[i]
	addsd	%xmm0, %xmm1		# w[i] + alpha*acc
	movsd	%xmm1, (%rax)		# w[i] = ...
	
	incq	%r8
	jmp	.Lstep3_outer
.Lstep3_done:

	# Epilogue
	leave
	ret

	.size gemver, .-gemver
