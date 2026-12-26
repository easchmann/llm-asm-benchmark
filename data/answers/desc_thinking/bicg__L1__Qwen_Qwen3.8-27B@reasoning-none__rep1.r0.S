	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V AMD64):
	# %rdi = m
	# %rsi = n
	# %rdx = A (row-major, n x m)
	# %rcx = s (m elements, output)
	# %r8  = q (n elements, output)
	# %r9  = p (m elements)
	# %rsp points to stack; 7th arg r is at 8(%rsp)

	# Save callee-saved registers we use: %rbx, %r12, %r13, %r14, %r15
	# and the stack pointer alignment is handled by calling convention
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r14		# extra to align? Actually let's be careful.
	# Let me re-do the prologue more carefully.

	# Actually, let me restart with a cleaner prologue.
	# We need: r (7th arg) at 8(%rsp) after push of rbp.
	# After pushing rbp, the 7th arg is at 8(%rsp).

	# Let me redo:
	popq	%r14
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	# That's wrong. Let me write it properly.

	.section .text
bicg:
	# m in %rdi, n in %rsi, A in %rdx, s in %rcx, q in %r8, p in %r9
	# r is at 8(%rsp) before we push anything

	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# At this point, rsp has been decremented by 8 (rbp) + 5*8 = 48 bytes
	# The 7th arg r was at old_rsp + 8. 
	# After push rbp: new_rbp = old_rsp, so r is at 8(%rbp)
	# We don't modify rsp further before loading r, so r = 8(%rbp)
	movq	8(%rbp), %r15		# r15 = r (const double*)

	# Save inputs to registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbx		# rbx = s
	movq	%r8, %r11		# r11 = q (note: r11 is caller-saved, fine)
	movq	%r9, %r10		# r10 = p (r10 is caller-saved, fine)

	# Step 1: Zero out s[0..m-1]
	# Use rep stosd or memset-like loop
	# s is at rbx, m doubles = 8*m bytes
	# We can use movapd + rep, or just a loop
	# Since m can be small, let's do a simple loop with zeroing

	# Zero s
	movq	%r12, %rcx		# rcx = m (count of doubles)
	lea	(%rbx), %rdi		# rdi = s
	# Zero 8*m bytes
	# Use memset-like: store zero doubles
	xorpd	%xmm0, %xmm0
	movl	%edi, %ecx		# ecx = m (doubles)
	jmp	.Lzero_loop_setup
.Lzero_loop_setup:
	movq	%rbx, %rdi		# rdi = current write ptr
.Lzero_loop:
	movapd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jne	.Lzero_loop

	# Main loop: for i = 0 to n-1
	movq	$0, %rax		# rax = i (row index)
	cmpq	%r13, %rax		# compare i with n
	jge	.Ldone

.Lrow_loop:
	# Compute q[i] = sum_j A[i][j] * p[j]
	# s[j] += r[i] * A[i][j] for all j

	# Load r[i]
	movsd	(%r15, %rax, 8), %xmm0	# xmm0 = r[i]

	# Pointer to row i of A: A + i*m
	leaq	(%r14, %rax, 1), %r11	# Wait, need to multiply by m, not 1
	# A[i] = A + i * m * 8 bytes = A + i * m * 8
	# lea with scale: leaq (%r14, %rax, 8), %r11 gives A + i*8, that's wrong
	# We need A + i * (m*8)
	# Let's compute: row_ptr = A + i * m * 8
	# We can do: mulq %r12, %rax  -- but we're using rax for i. Let's use a different reg.

	# Let me restructure. Use %r14 = A, and compute row start.
	# Save i to a register
	movq	%rax, %r11		# r11 = i

	# row_start = A + i * m * 8
	# i * m = ?
	movq	%r11, %rax
	imulq	%r12, %rax		# rax = i * m
	leaq	(%r14, %rax, 8), %r11	# r11 = &A[i][0]

	# Now iterate over j = 0 to m-1
	# For each j:
	#   val = A[i][j] * p[j]
	#   q_sum += val
	#   s[j] += r[i] * A[i][j]

	movq	$0, %rcx		# rcx = j
	movq	%r12, %r8		# r8 = m (we'll use as loop bound, but r8 was q... let's save q ptr)
	# We need to be careful: r8 was q. Let's use a different register for m in loop.
	# We have: rbx=s, r10=p, r15=r, r12=m, r13=n, r11=row_ptr, r11=i (oops, conflict)

	# Let me reorganize registers:
	# r12 = m
	# r13 = n  
	# r14 = A
	# rbx = s
	# r10 = p
	# r15 = r
	# We need: q pointer. It was in r8 originally. Let me save it.

	# Actually, I overwrote r8. Let me save q pointer at the start.

	# Let me redo the register assignments more carefully.

	# I'll restart the whole function body with better register planning.

	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	# %rdi=m, %rsi=n, %rdx=A, %rcx=s, %r8=q, %r9=p, r at 8(%rsp)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	8(%rbp), %r15		# r15 = r
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbx		# rbx = s
	movq	%r8, %r11		# r11 = q  (r11 is caller-saved, we just use it)
	movq	%r9, %r10		# r10 = p

	# Zero s[0..m-1]
	movq	%r12, %rcx
	movq	%rbx, %rdi
	xorpd	%xmm0, %xmm0
.Lzero_s:
	movapd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jne	.Lzero_s

	# Outer loop over rows
	movq	$0, %rax
.Louter:
	cmpq	%r13, %rax
	jge	.Ldone

	# i = rax
	movq	%rax, %r11		# r11 = i
	# row_ptr = A + i*m*8
	movq	%rax, %r12
	# Oops, r12 is m. Let me use a different approach.
	# Compute i*m using a temporary.
	movq	%rax, %rdx		# rdx = i
	imulq	%r12, %rdx		# rdx = i*m
	leaq	(%r14, %rdx, 8), %rdx	# rdx = &A[i][0]

	# Load r[i]
	movsd	(%r15, %rax, 8), %xmm1	# xmm1 = r[i]

	# Inner loop over columns j
	movq	$0, %rcx		# rcx = j
	movapd	%xmm1, %xmm3		# xmm3 = r[i] (keep a copy)
	# q[i] accumulator - we'll use a scalar double in memory or register
	# Let's use %xmm2 as accumulator for q[i], init to 0
	pxor	%xmm2, %xmm2		# xmm2 = 0.0 (q_sum)

.Linner:
	# A[i][j] is at rdx + j*8
	# p[j] is at r10 + j*8
	# s[j] is at rbx + j*8

	# Load A[i][j]
	movsd	(%rdx, %rcx, 8), %xmm4	# xmm4 = A[i][j]

	# Load p[j]
	movsd	(%r10, %rcx, 8), %xmm5	# xmm5 = p[j]

	# q_sum += A[i][j] * p[j]
	mulsd	%xmm4, %xmm5		# xmm5 = A[i][j] * p[j]
	addsd	%xmm5, %xmm2		# xmm2 += A[i][j] * p[j]

	# s[j] += r[i] * A[i][j]
	# tmp = r[i] * A[i][j]
	mulsd	%xmm3, %xmm4		# xmm4 = r[i] * A[i][j]
	# s[j] += xmm4
	movsd	(%rbx, %rcx, 8), %xmm5
	addsd	%xmm4, %xmm5		# xmm5 = s[j] + r[i]*A[i][j]
	movsd	%xmm5, (%rbx, %rcx, 8)	# store back to s[j]

	incq	%rcx
	cmpq	%r12, %rcx
	jne	.Linner

	# Store q[i] = xmm2
	movsd	%xmm2, (%r11_q)	# Need q pointer. r11 was i. Let me fix.

	# I lost the q pointer. Let me use a different register.
	# Let me restart once more with clean register allocation.

	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	8(%rbp), %r15		# r15 = r
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbx		# rbx = s
	movq	%r9, %r10		# r10 = p
	# r8 = q, save it
	movq	%r8, %r11		# r11 = q

	# Zero s
	movq	%r12, %rcx
	movq	%rbx, %rdi
	xorpd	%xmm0, %xmm0
.Lzs:
	movapd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jne	.Lzs

	movq	$0, %rax
.Lout:
	cmpq	%r13, %rax
	jge	.Lend

	movq	%rax, %r11		# r11 = i  -- wait, r11 is q!
	# Ugh. Let me use rdi for i.

	movq	%rax, %rdi		# rdi = i
	# row_ptr = A + i*m*8
	movq	%rdi, %rax
	imulq	%r12, %rax
	leaq	(%r14, %rax, 8), %rax	# rax = &A[i][0]

	movsd	(%r15, %rdi, 8), %xmm1	# xmm1 = r[i]
	movapd	%xmm1, %xmm3		# xmm3 = r[i] copy
	pxor	%xmm2, %xmm2		# xmm2 = q_sum = 0

	movq	$0, %rcx
.Lin:
	movsd	(%rax, %rcx, 8), %xmm4	# xmm4 = A[i][j]
	movsd	(%r10, %rcx, 8), %xmm5	# xmm5 = p[j]
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm2
	mulsd	%xmm3, %xmm4		# xmm4 = r[i]*A[i][j]
	movsd	(%rbx, %rcx, 8), %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, (%rbx, %rcx, 8)
	incq	%rcx
	cmpq	%r12, %rcx
	jne	.Lin

	movsd	%xmm2, (%r11, %rdi, 8)	# q[i] = q_sum  -- r11=q, rdi=i

	movq	%rdi, %rax
	addq	$1, %rax
	jmp	.Lout

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
