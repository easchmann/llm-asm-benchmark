	.text
	.globl	bicg
	.type	bicg, @function
	.section	.note.GNU-stack,"",@progbits

bicg:
	# Prologue: save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = s
	# r8  = q
	# r9  = p
	# [rsp+6*8] = r  (7th arg on stack, after 6 pushes, original rsp is rsp+48)
	# Wait, let me recalculate. After pushing 6 registers, rsp is decreased by 48.
	# The original stack pointer (at function entry) is now at rsp + 48.
	# The 7th argument (r) is at original rsp + 0, which is rsp + 48.
	
	movq	%rdi, %r12	# r12 = m
	movq	%rsi, %r13	# r13 = n
	movq	%rdx, %r14	# r14 = A
	movq	%rcx, %rbx	# rbx = s
	movq	%r8,	%r15	# r15 = q
	movq	%r9,	%rbp	# rbp = p
	movq	48(%rsp), %r14  # Wait, I already have r14 = A. Need to save r pointer differently.
	
	# I have: r12=m, r13=n, r14=A, rbx=s, r15=q, rbp=p
	# I need r pointer. Let me use r14 temporarily? No, r14 is A.
	# I have 6 callee-saved registers and they're all used.
	# I need to save the r pointer somewhere. Let me push it or use the stack.
	# Actually, I can store r on the stack or use a different approach.
	# Let me save r in r14 and move A elsewhere, but I don't have another register.
	# Alternative: store r pointer on the stack in a dedicated slot.
	
	# Let me redo: I'll save r on the stack.
	movq	48(%rsp), %r14  # This is wrong, r14 is A
	# Let me be more careful. Let me re-save everything cleanly.
	
	# Pop and re-push to get clean state
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	# Now re-save with a clear plan
	# Callee-saved: rbx, r12, r13, r14, r15, rbp
	# r12 = m
	# r13 = n
	# r14 = A
	# rbx = s
	# r15 = q
	# rbp = p
	# r pointer: save on stack at rsp (after pushq %r15, the next slot)
	
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rsp    # No, this doesn't make sense. Let me just allocate stack space.

	# Let me just do it properly:
	# I'll save all needed values in registers and use the stack for r.
	
	# Start over cleanly:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Now rsp points to saved r15. Original rsp was rsp+48.
	# r is at rsp+48.
	
	movq	%rdi, %r12	# r12 = m
	movq	%rsi, %r13	# r13 = n
	movq	%rdx, %r14	# r14 = A
	movq	%rcx, %rbx	# rbx = s
	movq	%r8,	%r15	# r15 = q
	movq	%r9,	%rbp	# rbp = p
	
	# Save r pointer. I'll use the stack. Let me allocate 8 bytes.
	subq	$8, %rsp
	movq	48(%rsp+8), %rax   # rax = r pointer (48 from original rsp, which is now rsp+8+48... wait)
	
	# After 6 pushes, original rsp = rsp + 48. But I just subtracted 8, so now original rsp = rsp + 8 + 48 = rsp + 56.
	# So r is at rsp + 56.
	movq	56(%rsp), %rax   # rax = r pointer
	movq	%rax, 0(%rsp)    # Save r on stack
	
	# Now: r12=m, r13=n, r14=A, rbx=s, r15=q, rbp=p, r is at rsp+0

	# === Compute s = A^T * r ===
	# s has m elements. s[j] = sum over i=0 to n-1 of A[i*m + j] * r[i]
	# A is row-major, n rows, m columns.
	
	movq	$0, %rcx        # rcx = j (column index, 0 to m-1)
.Ls_loop:
	movq	%rcx, %rdi     # rdi = j
	# Compute s[j] = sum_i A[i*m + j] * r[i]
	# Use a dot product loop
	movq	$0.0, %xmm0     # accumulator = 0.0
	cvtsd2sd %xmm0, %xmm0 # Ensure it's double precision 0.0 (movq $0 gives 0x0000... which is 0.0 as double)
	movq	$0, %rdx        # rdx = i (row index)
.Ls_inner:
	# Check if i < n
	movq	%rdx, %rax
	cmpq	%r13, %rax
	je	.Ls_inner_end    # If i == n, done. Actually use jae since n>0
	jae	.Ls_inner_end
	
	# Compute index = i*m + j
	movq	%r12, %rax
	imulq	%rdx, %rax     # rax = i*m
	addq	%rdi, %rax     # rax = i*m + j
	shlq	$3, %rax       # rax = (i*m + j) * 8 (byte offset)
	addq	%r14, %rax     # rax = &A[i*m + j]
	
	# Load A[i*m + j]
	movsd	0(%rax), %xmm1
	
	# Load r[i]
	# r is at rsp+0, so r_ptr = [rsp+0]
	movq	0(%rsp), %rax   # rax = r pointer
	shlq	$3, %rdx        # Wait, I need r[i], not r[i*8] in the index. Let me use a separate index.
	# Actually, I overwrote rdx. Let me redo this more carefully.
	
	# Let me restart the inner loop with proper register usage.
	# This is getting messy. Let me think about a cleaner approach.
	
	# For s[j] = sum_i A[i*m+j] * r[i]
	# I can loop i from 0 to n-1.
	# For each i, compute offset = i*m + j, load A[offset], multiply by r[i], add to sum.
	
	# Let me use:
	# rax = i
	# rcx = j (already set)
	# A pointer in r14, r pointer from stack
	# accumulator in xmm0
	
	# I need to load r[i]. r is a pointer, so r[i] is at r + i*8.
	
	# Let me restructure:
	movq	$0, %rcx        # j
.Ls_outer:
	cmpq	%r12, %rcx
	jae	.Ls_done         # j >= m, done with s computation
	
	# Compute s[j]
	movq	$0.0, %xmm0     # sum = 0.0
	movq	$0, %rax        # i = 0
.Ls_inner2:
	movq	%rax, %rdx      # rdx = i
	cmpq	%r13, %rdx
	jae	.Ls_inner2_end   # i >= n
	
	# offset = i * m + j
	movq	%r12, %rdx
	imulq	%rax, %rdx     # rdx = i * m
	addq	%rcx, %rdx     # rdx = i * m + j
	shlq	$3, %rdx       # rdx = byte offset
	addq	%r14, %rdx     # rdx = &A[i*m + j]
	
	movsd	0(%rdx), %xmm1  # xmm1 = A[i*m + j]
	
	# Load r[i]
	movq	0(%rsp), %rdx   # rdx = r pointer
	movq	%rax, %rsi      # rsi = i
	shlq	$3, %rsi        # rsi = i * 8
	addq	%rdx, %rsi      # rsi = &r[i]
	movsd	0(%rsi), %xmm2 # xmm2 = r[i]
	
	mulsd	%xmm2, %xmm1   # xmm1 = A[i*m+j] * r[i]
	addsd	%xmm1, %xmm0   # sum += product
	
	# i++
	leaq	1(%rax), %rax
	jmp	.Ls_inner2
.Ls_inner2_end:
	
	# Store s[j]
	movq	%rcx, %rdx
	shlq	$3, %rdx       # rdx = j * 8
	addq	%rbx, %rdx     # rdx = &s[j]
	movsd	%xmm0, 0(%rdx)
	
	# j++
	leaq	1(%rcx), %rcx
	jmp	.Ls_outer
.Ls_done:

	# === Compute q = A * p ===
	# q has n elements. q[i] = sum over j=0 to m-1 of A[i*m + j] * p[j]
	# A is row-major, n rows, m columns.
	
	movq	$0, %rcx        # i (row index)
.Lq_outer:
	cmpq	%r13, %rcx
	jae	.Lq_done         # i >= n, done
	
	# Compute q[i] = sum_j A[i*m + j] * p[j]
	movq	$0.0, %xmm0     # sum = 0.0
	movq	$0, %rax        # j = 0
.Lq_inner:
	movq	%rax, %rdx
	cmpq	%r12, %rdx
	jae	.Lq_inner_end    # j >= m
	
	# offset = i * m + j
	movq	%r12, %rdx
	imulq	%rcx, %rdx     # rdx = i * m
	addq	%rax, %rdx     # rdx = i * m + j
	shlq	$3, %rdx       # rdx = byte offset
	addq	%r14, %rdx     # rdx = &A[i*m + j]
	
	movsd	0(%rdx), %xmm1  # xmm1 = A[i*m + j]
	
	# Load p[j]
	movq	%rax, %rdx
	shlq	$3, %rdx       # rdx = j * 8
	addq	%rbp, %rdx     # rdx = &p[j]
	movsd	0(%rdx), %xmm2 # xmm2 = p[j]
	
	mulsd	%xmm2, %xmm1   # xmm1 = A[i*m+j] * p[j]
	addsd	%xmm1, %xmm0   # sum += product
	
	# j++
	leaq	1(%rax), %rax
	jmp	.Lq_inner
.Lq_inner_end:
	
	# Store q[i]
	movq	%rcx, %rdx
	shlq	$3, %rdx       # rdx = i * 8
	addq	%r15, %rdx     # rdx = &q[i]
	movsd	%xmm0, 0(%rdx)
	
	# i++
	leaq	1(%rcx), %rcx
	jmp	.Lq_outer
.Lq_done:

	# Epilogue
	addq	$8, %rsp       # Remove the 8 bytes we allocated for r
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
