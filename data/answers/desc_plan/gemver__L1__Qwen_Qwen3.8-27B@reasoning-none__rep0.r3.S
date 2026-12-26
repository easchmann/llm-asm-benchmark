	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$80, %rsp

	# Preserve callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save n, A pointer
	movq	%rdi, %r14		# r14 = n
	movq	%rcx, %r12		# r12 = A pointer

	# Save u1, v1, u2, v2 pointers
	movq	%r8, %r13		# r13 = u1
	# r9 = v1 (caller saved, but we'll save it too for safety in long function)
	# Actually, let's save all pointers we need to stack to avoid clobbering issues
	# Since we have 12 args and only 8 reg args, args 9-12 are on stack.
	# But we want to use r9, r11 etc. Let's save them all to local vars.
	
	# Let's re-evaluate register usage to be safe.
	# Entry:
	# rdi = n
	# xmm0 = alpha
	# rdx = beta (wait, System V: double args go to xmm. 
	# 1. n (rdi)
	# 2. alpha (xmm0)
	 # 3. beta (xmm1)
	# 4. A (rcx)
	# 5. u1 (r8)
	# 6. v1 (r9)
	# 7. u2 (r10)
	# 8. v2 (r11)
	# 9. w (stack 0)
	# 10. x (stack 8)
	# 11. y (stack 16)
	# 12. z (stack 24)
	
	# My previous code assumed rsi, rdx for alpha, beta which is WRONG for System V ABI.
	# System V ABI:
	# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11
	# FP args: xmm0, xmm1, ...
	
	# Function signature:
	# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
	
	# Args:
	# 1. n (long) -> rdi
	# 2. alpha (double) -> xmm0
	# 3. beta (double) -> xmm1
	# 4. A (ptr) -> rsi
	# 5. u1 (ptr) -> rdx
	# 6. v1 (ptr) -> rcx
	# 7. u2 (ptr) -> r8
	# 8. v2 (ptr) -> r9
	# 9. w (ptr) -> r10
	# 10. x (ptr) -> r11
	# 11. y (ptr) -> stack 0
	# 12. z (ptr) -> stack 8
	
	# Let's reload everything into safe registers.
	
	# Save rsi, rdx, rcx, r8, r9, r10, r11 to local vars or callee saved regs.
	# We have r12-r15 free.
	
	movq	%rsi, %r12		# r12 = A
	movq	%rdx, %r13		# r13 = u1
	movq	%rcx, %r14		# r14 = v1
	movq	%r8,  %r15		# r15 = u2
	
	# r9 = v2
	# r10 = w
	# r11 = x
	# We need y, z from stack.
	
	movq	(%rsp), %rax		# Wait, stack args are at [rsp + 8] relative to entry rsp?
	# System V: extra args are pushed onto stack in order?
	# "The remaining arguments are passed on the stack".
	# Order: 9th, 10th, 11th, 12th.
	# The stack is pushed in reverse order? No, arguments are placed at addresses determined by the number of previous arguments.
	# Actually, the standard says they are placed on the stack in the order they appear in the function definition, but pushed such that the last one is at the lowest address?
	# Let's check a simple case.
	# If I call f(a,b,c,d,e,f,g,h,i,j,k,l), i,j,k,l are on stack.
	# i is at [rsp + 8], j at [rsp + 16], etc? Or i at [rsp], j at [rsp+8]?
	# The caller pushes arguments in reverse order? No, usually the callee accesses them at fixed offsets from RBP or RSP.
	# With RBP set up:
	# [rbp+8] = return address
	# [rbp+16] = arg 9 (w)
	# [rbp+24] = arg 10 (x)
	# [rbp+32] = arg 11 (y)
	# [rbp+40] = arg 12 (z)
	
	movq	16(%rbp), %rax	# rax = w
	movq	24(%rbp), %rbx	# rbx = x (rbx is callee saved, we pushed it, so we can overwrite the *value* in rbx but we already pushed the old rbx. So we can use rbx freely as scratch now, but we pushed it, so we need to pop it later. We are using it as a scratch register for pointers? No, we saved the *original* rbx. We can use rbx as a scratch register for the new value x.)
	
	# Wait, I pushed %rbx earlier. So the value in %rbx now is the argument x. I can use %rbx as scratch for 'x' pointer.
	# But I need to save the pointer 'w' somewhere safe.
	# Let's use stack for w, y, z pointers or unused callee-saved registers.
	# I used r12(A), r13(u1), r14(v1), r15(u2).
	# I need: v2, w, x, y, z.
	# I have r9 (v2), r10 (w), r11 (x) in caller-saved regs, but they are volatile.
	# Since I don't call any functions, I can use r9, r10, r11 directly if I don't clobber them.
	# But I might need more scratch registers.
	
	# Let's map:
	# r12: A
	# r13: u1
	# r14: v1
	# r15: u2
	# r9:  v2
	# r10: w
	# r11: x
	# rbx: y (loaded from stack)
	# rax: z (loaded from stack, or we load it into a reg we control)
	
	movq	32(%rbp), %rax	# rax = y
	movq	40(%rbp), %rcx	# rcx = z (rcx is caller saved, but we've overwritten the original rcx which was v1, and moved v1 to r14. So rcx is free.)
	
	# Now we have:
	# r14 = n (wait, I moved n to r14 earlier? No, I moved v1 to r14. Let's fix.)
	
	# Let's redo the mapping cleanly.
	
	# Callee Saved:
	# r12: A
	# r13: u1
	# r14: v1
	# r15: u2
	# rbx:  (we pushed it, so we can use it as scratch)
	# rbp:  (frame pointer)
	
	# Scratch / Volatile:
	# rax: n
	# rdx: v2 (was r9? No, r9 is v2. Let's move v2 to a safer place? No, r9 is fine if we don't clobber it. But we might need rdx for other things.)
	
	# Let's just save everything important to the stack or distinct registers.
	
	# Args:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = u1
	# rcx = v1
	# r8 = u2
	# r9 = v2
	# r10 = w
	# r11 = x
	# [rbp+16] = y
	# [rbp+24] = z
	
	# Save to registers:
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r12		# r12 = A
	movq	%rdx, %r13		# r13 = u1
	movq	%rcx, %r15		# r15 = v1
	movq	%r8,  %r11		# r11 = u2 (r11 was x, but we'll move x to another reg)
	movq	%r9,  %r10		# r10 = v2 (r10 was w, but we'll move w to another reg)
	
	# Now r10, r11, r12, r13, r14, r15 are used.
	# We need w, x, y, z.
	# w was in r10 (now v2). x was in r11 (now u2).
	# Let's use rbx for w, rcx for x, rdx for y, r8 for z?
	# rdx, rcx, r8 are caller saved. We can use them.
	
	# Load stack args:
	movq	16(%rbp), %rbx	# rbx = y ? No, 16 is y?
	# System V extra args order:
	# 9th: w
	# 10th: x
	# 11th: y
	# 12th: z
	
	# My previous analysis:
	# [rbp+16] = 9th arg = w
	# [rbp+24] = 10th arg = x
	# [rbp+32] = 11th arg = y
	# [rbp+40] = 12th arg = z
	
	movq	16(%rbp), %rcx	# rcx = w
	movq	24(%rbp), %rdx	# rdx = x
	movq	32(%rbp), %r8		# r8 = y
	movq	40(%rbp), %r9		# r9 = z
	
	# Summary of Pointer Registers:
	# r12: A
	# r13: u1
	# r15: v1
	# r11: u2
	# r10: v2
	# rcx: w
	# rdx: x
	# r8:  y
	# r9:  z
	# r14: n
	# xmm0: alpha (keep in xmm0? We might clobber it. Let's save to stack or xmm4)
	# xmm1: beta (save to xmm5)
	
	movsd	%xmm0, -64(%rbp)	# Save alpha to stack
	movsd	%xmm1, -56(%rbp)	# Save beta to stack
	
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %rax
.Lp1_i:
	cmpq	%r14, %rax
	je	.Lp1_done
	
	# Load u1[i], u2[i]
	movsd	(%r13,%rax,8), %xmm4
	movsd	(%r11,%rax,8), %xmm5
	
	# Pointers for row i of A
	movq	%rax, %r15
	imulq	%r14, %r15
	lea	(%r12,%r15,8), %r15	# r15 = &A[i][0]
	
	movq	$0, %rbx
.Lp1_j:
	cmpq	%r14, %rbx
	je	.Lp1_j_done
	
	# Vector check
	movq	%rbx, %r10
	addq	$8, %r10
	cmpq	%r14, %r10
	jge	.Lp1_scalar_tail
	
	lea	(%r15,%rbx,8), %r10	# r10 = &A[i][rbx]
	
	vmovupd	(%r15,%rbx,8), %ymm2	# v1
	vmovupd	(%r10), %ymm3		# Wait, r10 is &A[i][rbx]. r15 is &A[i][0].
	# I messed up pointers.
	# r12: A
	# r15: &A[i][0]
	# r13: u1
	# r15 is used for A row pointer.
	# Where is v1? r15 was v1, but I overwrote it.
	# Let's fix pointers.
	
	# Pointers:
	# r12: A
	# r13: u1
	# r15: v1
	# r11: u2
	# r10: v2
	# rcx: w
	# rdx: x
	# r8: y
	# r9: z
	# r14: n
	
	# In Phase 1 inner loop:
	# We need v1, v2, A[i]
	# v1 is r15
	# v2 is r10
	# A[i] is r15 (conflict with v1!)
	
	# Let's rename:
	# r12: A
	# r13: u1
	# r14: n
	# r15: v1
	# r11: u2
	# r10: v2
	# rcx: w
	# rdx: x
	# r8: y
	# r9: z
	
	# Scratch: rax, rbx, rdi, rsi, rdx (used), rcx (used), r8 (used), r9 (used), r10 (used), r11 (used), r12 (used), r13 (used), r14 (used), r15 (used)
	# We are out of GPRs?
	# We have rax, rbx, rdi, rsi free?
	# rdi was n, moved to r14.
	# rsi was A, moved to r12.
	# So rax, rbx, rdi, rsi are scratch.
	
	# Phase 1 Inner Loop:
	# rax = i
	# rbx = j
	# r12 = A
	# r13 = u1
	# r15 = v1
	# r11 = u2
	# r10 = v2
	# r14 = n
	# rdi = scratch for A row ptr
	# rsi = scratch for other
	
	movsd	(%r13,%rax,8), %xmm4	# u1[i]
	movsd	(%r11,%rax,8), %xmm5	# u2[i]
	
	movq	%rax, %rdi
	imulq	%r14, %rdi
	lea	(%r12,%rdi,8), %rdi		# rdi = &A[i][0]
	
	movq	$0, %rbx
.Lp1_j:
	cmpq	%r14, %rbx
	je	.Lp1_j_done
	
	movq	%rbx, %rsi
	addq	$8, %rsi
	cmpq	%r14, %rsi
	jge	.Lp1_scalar_tail
	
	# Vector Body
	lea	(%rdi,%rbx,8), %rsi		# rsi = &A[i][rbx]
	
	vmovupd	(%r15,%rbx,8), %ymm2	# v1
	vmovupd	(%r10,%rbx,8), %ymm3	# v2
	vmovupd	(%rsi), %ymm4			# A[i] (clobber xmm4? Yes, but we re-load u1/i2 if needed? No, we need u1/u2. Let's use xmm6/7 for u1/u2)
	
	# Reload u1/u2 to xmm6/7 to preserve xmm4/5?
	# Actually, let's load u1/u2 once per row i.
	# They are in xmm6 and xmm7.
	
	vbroadcastsd	%xmm6, %ymm8		# u1
	vbroadcastsd	%xmm7, %ymm9		# u2
	
	vmulpd	%ymm8, %ymm2, %ymm10	# u1 * v1
	vmulpd	%ymm9, %ymm3, %ymm11	# u2 * v2
	vaddpd	%ymm11, %ymm10, %ymm12	# sum
	vaddpd	%ymm12, %ymm4, %ymm13	# A + sum
	vmovupd	%ymm13, (%rsi)
	
	addq	$8, %rbx
	jmp	.Lp1_j

.Lp1_scalar_tail:
	movsd	(%rdi,%rbx,8), %xmm0
	movsd	(%r15,%rbx,8), %xmm1
	movsd	(%r10,%rbx,8), %xmm2
	
	mulsd	%xmm6, %xmm1		# u1 * v1
	mulsd	%xmm7, %xmm2		# u2 * v2
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%rbx,8)
	
	addq	$1, %rbx
	jmp	.Lp1_j

.Lp1_j_done:
	addq	$1, %rax
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: x[i] += beta * sum_j(A[j][i] * y[j])
	# x is rdx
	# y is r8
	# A is r12
	# n is r14
	# beta is at -56(%rbp)
	
	movq	$0, %rax
.Lp2_i:
	cmpq	%r14, %rax
	je	.Lp2_done
	
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0
	movq	$0, %rbx
.Lp2_j:
	cmpq	%r14, %rbx
	je	.Lp2_j_done
	
	# Load A[j][i]
	# A is row major. A[j][i] is at A + j*n + i
	# Address = r12 + (rbx * r14 + rax) * 8
	movq	%rbx, %rdi
	imulq	%r14, %rdi
	addq	%rax, %rdi
	movsd	(%r12,%rdi,8), %xmm1
	
	movsd	(%r8,%rbx,8), %xmm2	# y[j]
	
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	
	addq	$1, %rbx
	jmp	.Lp2_j
.Lp2_j_done:
	
	movsd	-56(%rbp), %xmm1		# beta
	mulsd	%xmm1, %xmm0			# sum * beta
	
	movsd	(%rdx,%rax,8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx,%rax,8)
	
	addq	$1, %rax
	jmp	.Lp2_i
.Lp2_done:

	# Phase 3: x[i] += z[i]
	# x is rdx
	# z is r9
	
	movq	$0, %rax
.Lp3:
	cmpq	%r14, %rax
	je	.Lp3_done
	
	movq	%rax, %rbx
	addq	$8, %rbx
	cmpq	%r14, %rbx
	jge	.Lp3_scalar
	
	vmovupd	(%rdx,%rax,8), %ymm0
	vmovupd	(%r9,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	
	addq	$8, %rax
	jmp	.Lp3

.Lp3_scalar:
	movsd	(%rdx,%rax,8), %xmm0
	movsd	(%r9,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx,%rax,8)
	
	addq	$1, %rax
	jmp	.Lp3
.Lp3_done:

	# Phase 4: w[i] += alpha * sum_j(A[i][j] * x[j])
	# w is rcx
	# A is r12
	# x is rdx
	# alpha is at -64(%rbp)
	
	movq	$0, %rax
.Lp4_i:
	cmpq	%r14, %rax
	je	.Lp4_done
	
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0
	movq	$0, %rbx
	
	# Row pointer for A
	movq	%rax, %rdi
	imulq	%r14, %rdi
	lea	(%r12,%rdi,8), %rdi		# rdi = &A[i][0]
	
.Lp4_j:
	cmpq	%r14, %rbx
	je	.Lp4_j_done
	
	movq	%rbx, %rsi
	addq	$8, %rsi
	cmpq	%r14, %rsi
	jge	.Lp4_scalar
	
	vmovupd	(%rdi,%rbx,8), %ymm1	# A[i][j]
	vmovupd	(%rdx,%rbx,8), %ymm2	# x[j]
	vfmadd231pd	%ymm1, %ymm2, %ymm0
	
	addq	$8, %rbx
	jmp	.Lp4_j

.Lp4_scalar:
	movsd	(%rdi,%rbx,8), %xmm1
	movsd	(%rdx,%rbx,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	
	addq	$1, %rbx
	jmp	.Lp4_j
.Lp4_j_done:
	
	# Reduce ymm0 to scalar
	vextractf128	$1, %ymm0, %xmm1
	haddpd	%xmm1, %xmm0
	haddpd	%xmm0, %xmm0
	movsd	%xmm0, %xmm1
	
	movsd	-64(%rbp), %xmm2		# alpha
	mulsd	%xmm2, %xmm1
	
	movsd	(%rcx,%rax,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx,%rax,8)
	
	addq	$1, %rax
	jmp	.Lp4_i
.Lp4_done:

	# Restore
	addq	$80, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
