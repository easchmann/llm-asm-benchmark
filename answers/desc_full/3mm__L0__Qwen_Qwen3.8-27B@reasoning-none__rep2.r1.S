	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	subq	$8, %rsp

	# Save parameters (original: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm)
	# But we pushed, so stack args are at:
	# rsp+8+40 = rsp+48 for r8 (nm)
	# Actually let me recount. We pushed 6 registers: rbp, r12, r13, r14, r15, rbx
	# Then subq $8 for alignment.
	# Original arguments are in registers:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, r10=A, r11=B, r12? No, r12 is callee-saved.
	# Wait, System V: rdi, rsi, rdx, rcx, r8, r9 are the 6 integer/pointer args.
	# The function has: ni, nj, nk, nl, nm, E, A, B, F, C, D, G
	# That's 12 parameters. The first 6 go in registers, the rest on stack.
	# So:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8 = nm
	# r9 = E
	# [rsp+48] = A   (after our pushes: rsp points to our local space)
	# Let me recalculate the stack offsets.
	
	# After our prologue (6 pushes + subq $8), the original stack frame is:
	# The original [rsp] at entry had:
	#   [orig_rsp+0]  = return address (not stored, it's in %rip... actually for function calls)
	#   Actually, before any pushes, the caller's stack had:
	#   [rsp+0]  = A (7th arg)
	#   [rsp+8]  = B (8th arg)
	#   [rsp+16] = F (9th arg)
	#   [rsp+24] = C (10th arg)
	#   [rsp+32] = D (11th arg)
	#   [rsp+40] = G (12th arg)
	
	# We pushed 6 registers and subtracted 8. So the original [rsp] is now at [rsp + 6*8 + 8] = [rsp + 56]
	# Wait: 6 pushes = 48 bytes, plus subq $8 = 56 bytes total from original rsp.
	# So:
	# A is at [rsp+56]
	# B is at [rsp+64]
	# F is at [rsp+72]
	# C is at [rsp+80]
	# D is at [rsp+88]
	# G is at [rsp+96]
	
	# Save parameters to callee-saved registers
	movq	%rdi, %r15		# r15 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8, %r14		# r14 = nm
	movq	%r9, %r11		# Wait, r9 is caller-saved. Let me use a different reg.
	
	# Actually, let me use:
	# r15 = ni
	# rbx = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# And for pointers, I'll load them from stack as needed, or save them.
	
	# E is in r9 (caller-saved, we can use it freely)
	# Let me save E to a register we control. I'll use r11 for E temporarily, but r11 is caller-saved.
	# Better: save E to stack or use it directly.
	
	# Let me reorganize:
	# r15 = ni
	# rbx = nj  
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# E = r9 (keep in r9, it's caller-saved but we're in our function)
	
	# Load pointers from stack
	# A at [rsp+56], B at [rsp+64], F at [rsp+72], C at [rsp+80], D at [rsp+88], G at [rsp+96]
	
	# Store pointers in registers:
	movq	56(%rsp), %r11	# r11 = A (caller-saved, but we'll save/clobber as needed)
	movq	64(%rsp), %r10	# r10 = B
	movq	72(%rsp), %r8		# r8 = F
	movq	80(%rsp), %r9		# Wait, r9 was E. Conflict!
	
	# Let me redo this more carefully.
	
	# Parameters in registers at entry:
	# rdi = ni -> save to r15
	# rsi = nj -> save to rbx
	# rdx = nk -> save to r12
	# rcx = nl -> save to r13
	# r8  = nm -> save to r14
	# r9  = E  -> keep in r9 for now (caller-saved, we can use)
	
	# Stack args (original rsp, now at rsp+56):
	# [rsp+56] = A
	# [rsp+64] = B
	# [rsp+72] = F
	# [rsp+80] = C
	# [rsp+88] = D
	# [rsp+96] = G
	
	# I need to save all these. Let me use a different approach - save them to a local array.
	
	# Clear r9 (E pointer) and reload
	movq	%rdi, %r15		# ni
	movq	%rsi, %rbx		# nj
	movq	%rdx, %r12		# nk
	movq	%rcx, %r13		# nl
	movq	%r8, %r14		# nm
	
	# E was in r9. Save it:
	# I'll store E to a known location. Let me use [rsp] for locals.
	# Current rsp: after 6 pushes and subq $8
	# I have 8 bytes of local space (from subq $8)
	# Let me allocate more.
	
	# Actually, let me just re-read the stack args and save them properly.
	
	# Reset: let me use r10, r11 for A and B, and load others as needed.
	
	# For now, let me just compute all three GEMMs in a straightforward way.
	
	# Phase 1: E = A * B
	# E[i,j] = sum_k A[i,k] * B[k,j]
	
	# Phase 2: F = C * D  
	# F[i,j] = sum_k C[i,k] * D[k,j]
	
	# Phase 3: G = E * F
	# G[i,j] = sum_k E[i,k] * F[k,j]
	
	# Let me reload pointers and set up.
	
	# Load A, B pointers
	movq	56(%rsp), %r10	# A
	movq	64(%rsp), %r11	# B
	# E is still in r9? No, I didn't save it. Let me save it first.
	
	# Hmm, I'm overcomplicating this. Let me start over with a clean approach.
	
	movq	%rdi, %r15		# r15 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8, %r14		# r14 = nm
	movq	%r9, %r11		# r11 = E (temporarily)
	
	# Load pointers from stack
	movq	56(%rsp), %r10	# r10 = A
	movq	64(%rsp), %r9		# r9 = B
	movq	72(%rsp), %r8		# r8 = F
	movq	80(%rsp), %r12	# No, r12 = nk. Conflict.
	
	# I need more registers. Let me use a scratch area on stack for pointers.
	
	# Let me allocate 64 bytes for pointer storage.
	# I'll do it differently.
	
	# OK new approach: save all pointers to local variables on the stack.
	
	# Current layout:
	# [rsp]     : 8 bytes local (from subq $8)
	# [rsp+8]   : saved rbx
	# [rsp+16]  : saved r15
	# [rsp+24]  : saved r14
	# [rsp+32]  : saved r13
	# [rsp+40]  : saved r12
	# [rsp+48]  : saved rbp
	# [rsp+56]  : A
	# [rsp+64]  : B
	# [rsp+72]  : F
	# [rsp+80]  : C
	# [rsp+88]  : D
	# [rsp+96]  : G
	
	# I'll use the top of stack for my working pointers.
	# Let me just do the computations in-place, loading as needed.
	
	# Phase 1: E = A * B
	# A is at [rsp+56], B is at [rsp+64], E is in %r11
	
	# For each i in [0, ni):
	#   For each j in [0, nj):
	#     sum = 0
	#     For k in [0, nk):
	#       sum += A[i*nk+k] * B[k*nj+j]
	#     E[i*nj+j] = sum
	
	# I'll use a simple scalar approach for correctness.
	
	# Save E pointer
	movq	%r11, %r9		# r9 = E (r11 was E)
	# Wait, I set r11 = E earlier. Let me just use r9 for E.
	movq	%r9, %r9		# r9 = E
	
	# Reload:
	# r15 = ni, rbx = nj, r12 = nk, r13 = nl, r14 = nm
	# A = [rsp+56], B = [rsp+64], F = [rsp+72], C = [rsp+80], D = [rsp+88], G = [rsp+96]
	# E = r9 (loaded from r8 which was nm... no)
	
	# I'm going in circles. Let me just write clean code.
	
	# Restart the body:
	
	# Sizes:
	# r15 = ni
	# rbx = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	
	# Pointers (from stack, original offsets + 56):
	# A = [rsp+56]
	# B = [rsp+64]
	# F = [rsp+72]
	# C = [rsp+80]
	# D = [rsp+88]
	# G = [rsp+96]
	# E = original r9
	
	# Save E to a register I control. r9 is caller-saved, I can use it.
	# But I need to be careful. Let me just use r9 for E throughout.
	
	# Let me verify: at function entry, r9 = E. I haven't modified r9 yet? 
	# I did: movq %r9, %r11 which reads r9. Then I did movq %r8, %r14 which uses r8.
	# r9 should still have E. Let me trust that and use r9 for E.
	
	# Phase 1: E = A * B
	# A = [rsp+56], B = [rsp+64]
	
	# i loop: i = 0 to ni-1
	movq	$0, %rax		# rax = i
.Lphase1_i:
	cmpq	%r15, %rax
	jge	.Lphase1_done
	
	# j loop: j = 0 to nj-1
	movq	$0, %rcx		# rcx = j
.Lphase1_j:
	cmpq	%rbx, %rcx
	jge	.Lphase1_next_i
	
	# Compute E[i*nj + j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
	# Initialize sum to 0
	movsd	$0.0, %xmm0	# Hmm, let me use an explicit zero
	
	# Better:
	movl	$0, %eax
	movsd	%xmm0, %xmm0	# Not quite. Let me use:
	# Set xmm0 to 0
	pxor	%xmm0, %xmm0
	
	# k loop
	movq	$0, %rdx		# rdx = k
.Lphase1_k:
	cmpq	%r12, %rdx
	jge	.Lphase1_end_k
	
	# Load A[i*nk + k]
	# A is at [rsp+56]
	# index = i*nk + k
	movq	%rax, %r11
	imulq	%r12, %r11		# r11 = i * nk
	addq	%rdx, %r11		# r11 = i*nk + k
	# A + r11*8
	movq	56(%rsp), %r10	# r10 = A
	shlq	$3, %r11		# r11 = (i*nk+k) * 8
	addq	%r10, %r11		# r11 = &A[i*nk+k]
	movsd	(%r11), %xmm1	# xmm1 = A[i*nk+k]
	
	# Load B[k*nj + j]
	# B is at [rsp+64]
	movq	%rdx, %r11
	imulq	%rbx, %r11		# r11 = k * nj
	addq	%rcx, %r11		# r11 = k*nj + j
	movq	64(%rsp), %r10	# r10 = B
	shlq	$3, %r11		# r11 = (k*nj+j) * 8
	addq	%r10, %r11		# r11 = &B[k*nj+j]
	movsd	(%r11), %xmm2	# xmm2 = B[k*nj+j]
	
	# Multiply and add
	mulpd	%xmm2, %xmm1	# xmm1 = A[i*nk+k] * B[k*nj+j]
	addpd	%xmm1, %xmm0	# xmm0 += product
	
	# Next k
	incq	%rdx
	jmp	.Lphase1_k
.Lphase1_end_k:
	
	# Store E[i*nj + j] = xmm0
	# E is in r9
	movq	%rax, %r11
	imulq	%rbx, %r11		# r11 = i * nj
	addq	%rcx, %r11		# r11 = i*nj + j
	shlq	$3, %r11		# r11 = (i*nj+j) * 8
	addq	%r9, %r11		# r11 = &E[i*nj+j]
	movsd	%xmm0, (%r11)
	
	# Next j
	incq	%rcx
	jmp	.Lphase1_j
.Lphase1_next_i:
	
	incq	%rax
	jmp	.Lphase1_i
.Lphase1_done:
	
	# Phase 2: F = C * D
	# F = [rsp+72], C = [rsp+80], D = [rsp+88]
	
	# i loop: i = 0 to nj-1
	movq	$0, %rax		# rax = i
.Lphase2_i:
	cmpq	%rbx, %rax
	jge	.Lphase2_done
	
	# j loop: j = 0 to nl-1
	movq	$0, %rcx		# rcx = j
.Lphase2_j:
	cmpq	%r13, %rcx
	jge	.Lphase2_next_i
	
	# F[i*nl + j] = sum_{k=0}^{nm-1} C[i*nm+k] * D[k*nl+j]
	pxor	%xmm0, %xmm0
	
	movq	$0, %rdx		# rdx = k
.Lphase2_k:
	cmpq	%r14, %rdx
	jge	.Lphase2_end_k
	
	# Load C[i*nm + k]
	movq	%rax, %r11
	imulq	%r14, %r11		# r11 = i * nm
	addq	%rdx, %r11		# r11 = i*nm + k
	movq	80(%rsp), %r10	# r10 = C
	shlq	$3, %r11
	addq	%r10, %r11
	movsd	(%r11), %xmm1
	
	# Load D[k*nl + j]
	movq	%rdx, %r11
	imulq	%r13, %r11		# r11 = k * nl
	addq	%rcx, %r11		# r11 = k*nl + j
	movq	88(%rsp), %r10	# r10 = D
	shlq	$3, %r11
	addq	%r10, %r11
	movsd	(%r11), %xmm2
	
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	
	incq	%rdx
	jmp	.Lphase2_k
.Lphase2_end_k:
	
	# Store F[i*nl + j]
	movq	%rax, %r11
	imulq	%r13, %r11		# r11 = i * nl
	addq	%rcx, %r11		# r11 = i*nl + j
	shlq	$3, %r11
	movq	72(%rsp), %r10	# r10 = F
	addq	%r10, %r11
	movsd	%xmm0, (%r11)
	
	incq	%rcx
	jmp	.Lphase2_j
.Lphase2_next_i:
	
	incq	%rax
	jmp	.Lphase2_i
.Lphase2_done:
	
	# Phase 3: G = E * F
	# G = [rsp+96], E = r9, F = [rsp+72]
	
	# i loop: i = 0 to ni-1
	movq	$0, %rax		# rax = i
.Lphase3_i:
	cmpq	%r15, %rax
	jge	.Lphase3_done
	
	# j loop: j = 0 to nl-1
	movq	$0, %rcx		# rcx = j
.Lphase3_j:
	cmpq	%r13, %rcx
	jge	.Lphase3_next_i
	
	# G[i*nl + j] = sum_{k=0}^{nj-1} E[i*nj+k] * F[k*nl+j]
	pxor	%xmm0, %xmm0
	
	movq	$0, %rdx		# rdx = k
.Lphase3_k:
	cmpq	%rbx, %rdx
	jge	.Lphase3_end_k
	
	# Load E[i*nj + k]
	movq	%rax, %r11
	imulq	%rbx, %r11		# r11 = i * nj
	addq	%rdx, %r11		# r11 = i*nj + k
	shlq	$3, %r11
	addq	%r9, %r11		# r11 = &E[i*nj+k]
	movsd	(%r11), %xmm1
	
	# Load F[k*nl + j]
	movq	%rdx, %r11
	imulq	%r13, %r11		# r11 = k * nl
	addq	%rcx, %r11		# r11 = k*nl + j
	shlq	$3, %r11
	movq	72(%rsp), %r10	# r10 = F
	addq	%r10, %r11
	movsd	(%r11), %xmm2
	
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	
	incq	%rdx
	jmp	.Lphase3_k
.Lphase3_end_k:
	
	# Store G[i*nl + j]
	movq	%rax, %r11
	imulq	%r13, %r11		# r11 = i * nl
	addq	%rcx, %r11		# r11 = i*nl + j
	shlq	$3, %r11
	movq	96(%rsp), %r10	# r10 = G
	addq	%r10, %r11
	movsd	%xmm0, (%r11)
	
	incq	%rcx
	jmp	.Lphase3_j
.Lphase3_next_i:
	
	incq	%rax
	jmp	.Lphase3_i
.Lphase3_done:
	
	# Epilogue
	addq	$8, %rsp
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size mm3, .-mm3
