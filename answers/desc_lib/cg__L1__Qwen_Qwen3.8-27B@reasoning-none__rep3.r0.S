	.text
	.globl	cg
	.type	cg, @function

	# double cg(long nx, long ny, long nz, long iters,
	#           const double *b, double *x, double *work)
	#
	# x86-64 System V calling convention:
	#   rdi = nx
	#   rsi = ny
	#   rdx = nz
	#   rcx = iters
	#   r8  = b
	#   r9  = x
	#   stack[0] = work
	#
	# Returns in xmm0.

cg:
	push	rbp
	mov	rbp, rsp
	push	r12
	push	r13
	push	r14
	push	r15
	# 32-byte alignment for local variables
	and	rsp, -32

	# Load arguments
	mov	r12, rdi		# r12 = nx
	mov	r13, rsi		# r13 = ny
	mov	r14, rdx		# r14 = nz
	mov	r15, rcx		# r15 = iters

	# Pointers
	mov	rax, r8		# rax = b
	mov	rbx, r9		# rbx = x

	# work pointer from stack
	mov	rdi, [rbp+48]		# work (offset: 7 push/and = 7*8 + 8(rbp) = 64? let me recount)
	# Actually: push rbp (8), push r12 (8), push r13 (8), push r14 (8), push r15 (8), and rsp,-32
	# Stack layout at entry after prologue:
	#   [rsp+0]  = saved r15
	#   [rsp+8]  = saved r14
	#   [rsp+16] = saved r13
	#   [rsp+24] = saved r12
	#   [rsp+32] = saved rbp
	#   [rsp+40] = return address
	#   [rsp+48] = 7th arg (work)
	# But we did `and rsp, -32` so the alignment may have shifted. Let me recompute.
	# Before `and rsp, -32`, rsp points to saved r15.
	# After `and rsp, -32`, rsp is aligned but lower.
	# The work pointer was at the original rsp+48 (from function entry rsp).
	# Let me use the original entry rsp. Actually, it's easier to just save work before alignment.

	# Let me redo this more carefully.

	# I'll reload work from the stack at the original position.
	# Actually, the simplest approach: save work in a register before alignment.

	# Let me restructure the prologue.
	# I'll just use a different approach: compute offsets from rbp.
	# rbp points to saved rbp.
	# [rbp+8]  = saved r15
	# [rbp+16] = saved r14
	# [rbp+24] = saved r13
	# [rbp+32] = saved r12
	# [rbp+40] = return address
	# [rbp+48] = work pointer (7th arg)
	# [rbp+56] = padding? No, on x86-64 Linux, args are in registers first 6, 7th on stack.
	
	# So work is at [rbp+48].
	mov	rdi, [rbp+48]		# rdi = work

	# Total number of grid points
	mov	rax, r12		# rax = nx
	mul	rax, r13		# rax = nx*ny (rdx = high, ignore)
	mul	rax, r14		# rax = nx*ny*nz = total points
	mov	r8, rax		# r8 = ntotal

	# work has 3*ntotal elements. Let's define:
	# work[0 .. ntotal-1]       = A(x) initially, then reused
	# work[ntotal .. 2*ntotal-1] = temp for A(p)
	# work[2*ntotal .. 3*ntotal-1] = temp for r after update, or for other uses
	# Actually, let's plan:
	# We need to store A(x), r, p, and A(p).
	# r and p each need ntotal doubles. A(p) needs ntotal. A(x) needs ntotal.
	# Total: 4*ntotal doubles. We have 3*ntotal.
	# 
	# Strategy: 
	# - Store A(x) in work[0..ntotal-1]
	# - Compute r = b - A(x), store in work[ntotal..2*ntotal-1]
	# - p = r, so p is in work[ntotal..2*ntotal-1] initially (same as r)
	# - But we need to keep p separate from r as they diverge.
	# - We need a separate buffer for p. 
	# - Let's use work[0..ntotal-1] for A(p) during iteration (we can overwrite A(x) after r is computed)
	# - work[ntotal..2*ntotal-1] for r
	# - work[2*ntotal..3*ntotal-1] for p
	# - x is in the original x array.
	# - b is read-only.
	#
	# This works! 3*ntotal total.

	# Set up pointers:
	# pA_x  = work[0]           (A(x), later A(p))
	# pR    = work[ntotal]
	# pP    = work[2*ntotal]

	mov	r9d, 0
	shl	r9, 3		# r9 = ntotal * 8
	add	r9, rdi		# r9 = work + ntotal*8 = pR
	mov	r10, r9
	add	r10, rdi		# r10 = work + 2*ntotal*8... wait, rdi was overwritten
	# I need to be more careful. Let me use different registers.

	# Let me use:
	# r11 = work pointer (base)
	# Then compute pA, pR, pP.

	# Let me restart the register allocation more carefully.
	#
	# Registers:
	# r12 = nx
	# r13 = ny
	# r14 = nz
	# r15 = iters
	# rax = b
	# rbx = x
	# r8  = work
	# r9  = ntotal
	# We'll use r10, r11, r12, r13, r14, r15 as needed for loop vars etc.
	# But r12-r15 are callee-saved and hold our args. Let's reload args into more registers.

	# Actually, let me just use a cleaner approach. Let me save all args in callee-saved regs
	# and use the rest freely.

	# r12 = nx
	# r13 = ny  
	# r14 = nz
	# r15 = iters
	# r8 = ntotal (computed above, but I overwrote r8? No, I set r8=rax which is ntotal)
	# Wait, I moved r8 = rax after computing ntotal. But then I used r9 for something else.
	# Let me trace through again.

	# After:
	#   mov r8, rax   # r8 = ntotal
	#   mov r9d, 0; shl r9,3; add r9,rdi  # this overwrote r9 which was x
	#   I need x! Let me save x in a callee-saved register.

	# OK let me just rewrite the whole thing cleanly.

	# Clean register plan:
	# r12 = nx
	# r13 = ny
	# r14 = nz
	# r15 = iters
	# r8  = b
	# r9  = x
	# [rbp+48] = work
	# r10 = ntotal
	# r11 = free
	# rax, rbx, rcx, rdx, rsi, rdi = free for computation

cg:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	and	rsp, -32

	mov	r12, rdi		# nx
	mov	r13, rsi		# ny
	mov	r14, rdx		# nz
	mov	r15, rcx		# iters
	mov	r8,  r8		# b
	mov	r9,  r9		# x
	mov	r10, qword ptr [rbp+40]		# work (7th arg on stack)
	
	# Wait, let me recount stack offsets.
	# Entry: rsp points to work (7th arg)
	# push rbp: rsp-8, [rsp+8]=work... no wait.
	# At function entry, rsp points to the 7th argument.
	# push rbp: saves old rbp, rsp decreases by 8. Now [rsp+8] = work, [rsp+0] = old rbp.
	# push rbx: rsp decreases by 8. [rsp+16]=work, [rsp+8]=old rbp, [rsp+0]=rbx.
	# push r12: [rsp+24]=work
	# push r13: [rsp+32]=work
	# push r14: [rsp+40]=work
	# push r15: [rsp+48]=work
	# and rsp,-32: rsp is aligned, but the offset from rbp is fixed.
	# rbp = rsp + 8 (from the push rbp)
	# So [rbp+0] = old rbp... no.
	# After push rbp: rsp = old_rsp - 8. rbp = old_rsp. [rbp-8] = work. No wait.
	# push rbp: saves rbp at [rsp] after decrement. So [rsp] = old rbp, rsp = old_rsp - 8.
	# Then mov rbp, rsp: rbp = old_rsp - 8.
	# So [rbp+8] = old rbp, [rbp+16] = work? No.
	# At entry, [rsp] = work (7th arg).
	# push rbp: [rsp-8] = old rbp, rsp = rsp-8. Now [rsp+8] = work, [rsp] = old rbp.
	# mov rbp, rsp: rbp = rsp. So [rbp+8] = work, [rbp+0] = old rbp.
	# push rbx: [rsp-8] = rbx, rsp = rsp-8. [rbp+16] = work, [rbp+8] = old rbp, [rbp] = rbx.
	# push r12: [rbp+24] = work
	# push r13: [rbp+32] = work
	# push r14: [rbp+40] = work
	# push r15: [rbp+48] = work
	# So work is at [rbp+48].

	mov	r10, qword ptr [rbp+48]		# work

	# Compute ntotal = nx * ny * nz
	mov	rax, r12
	imul	rax, r13
	imul	rax, r14
	mov	r11, rax		# r11 = ntotal

	# Pointer setup:
	# pA = r10              (work[0], will hold A(x) then A(p))
	# pR = r10 + ntotal*8   (work[ntotal])
	# pP = r10 + 2*ntotal*8 (work[2*ntotal])
	
	lea	rax, [r10 + r11*8]		# rax = pR
	lea	rcx, [r10 + r11*16]		# rcx = pP
	mov	rbx, rax		# rbx = pR (we'll use rbx for pR)
	
	# Actually let me use:
	# r10 = pA
	# rbx = pR
	# rcx = pP
	# r8 = b
	# r9 = x
	# r12 = nx, r13 = ny, r14 = nz, r11 = ntotal, r15 = iters

	# Step 1: Compute A(x) and store in work[0..ntotal-1]
	# Step 2: r = b - A(x), store in work[ntotal..2*ntotal-1]
	# Step 3: p = r, copy to work[2*ntotal..3*ntotal-1]
	# Step 4: rr = dot(r, r)
	# Step 5: Conjugate gradient loop

	# Helper: compute A(u) for array u, store in array dest
	# A(u)[i,j,k] = 6*u[i,j,k] - neighbors
	# We'll do this with a triple-nested loop over i,j,k.
	# For each point, compute index and access neighbors.

	# Let's write a subroutine-like block. Since we can't call functions,
	# we'll inline it or use jumps.

	# Define: compute_A(src, dest, nx, ny, nz)
	# src in rsi, dest in rdx, nx in r12, ny in r13, nz in r14

	# I'll write the A computation inline each time, or use a loop with a label.
	# Since we need to do it multiple times, let's use a helper via jump.
	# Actually, let's just inline it.

	# First A(x): src=x (r9), dest=work (r10)
	# We need to iterate i=0..nx-1, j=0..ny-1, k=0..nz-1
	# idx = (i*ny + j)*nz + k
	# A[idx] = 6*x[idx]
	#   if i>0: A[idx] -= x[idx - ny*nz]
	#   if i<nx-1: A[idx] -= x[idx + ny*nz]
	#   if j>0: A[idx] -= x[idx - nz]
	#   if j<ny-1: A[idx] -= x[idx + nz]
	#   if k>0: A[idx] -= x[idx - 1]
	#   if k<nz-1: A[idx] -= x[idx + 1]

	# Let's do this with nested loops.
	# Outer: i from 0 to nx-1
	# Middle: j from 0 to ny-1
	# Inner: k from 0 to nz-1

	# I'll use r12, r13, r14 for nx, ny, nz (already set)
	# Use rax, rbx, rcx, rdx, rsi, rdi for loop counters and index

	# For the first A(x) computation:
	# src = r9 (x), dest = r10 (work)
	# We need to be careful not to clobber r12, r13, r14, r11, r15, r8, r9

	# Let me use:
	# rdi = i loop var
	# rsi = j loop var  
	# rdx = k loop var
	# rax = base index for current i,j
	# rbx = current index

	# Compute A(x) into work
	mov	rdi, 0			# i = 0
.cg_A_x_i_loop:
	cmp	rdi, r12
	jge	.cg_A_x_done
	# rax = i * ny * nz
	mov	rax, rdi
	mov	rcx, r13
	mul	rcx			# rax = i * ny
	mul	r14			# rax = i * ny * nz
	mov	rbx, rax		# rbx = base for this i
	mov	rsi, 0			# j = 0
.cg_A_x_j_loop:
	cmp	rsi, r13
	jge	.cg_A_x_next_i
	# rbx += j * nz
	mov	rcx, rsi
	mul	rcx, r14		# rcx = j * nz
	add	rbx, rcx		# rbx = (i*ny + j)*nz
	mov	rdx, 0			# k = 0
.cg_A_x_k_loop:
	cmp	rdx, r14
	jge	.cg_A_x_next_j
	# rbx = current index
	mov	rcx, rbx
	# Load x[idx]
	movsd	xmm0, [r9 + rcx*8]
	mulsd	xmm0, [__six]		# 6*x[idx]
	# Subtract neighbors
	# i > 0?
	cmp	rdi, 1
	jle	.cg_no_im1
	# idx - ny*nz
	sub	rcx, r13
	mul	rcx, r14
	movsd	xmm1, [r9 + rcx*8]
	subsd	xmm0, xmm1
.cg_no_im1:
	# i < nx-1?
	mov	rcx, rdi
	add	rcx, 1
	cmp	rcx, r12
	jge	.cg_no_ip1
	# idx + ny*nz
	mov	rcx, rbx
	add	rcx, r13
	mul	rcx, r14
	movsd	xmm1, [r9 + rcx*8]
	subsd	xmm0, xmm1
.cg_no_ip1:
	# j > 0?
	cmp	rsi, 1
	jle	.cg_no_jm1
	# idx - nz
	mov	rcx, rbx
	sub	rcx, r14
	movsd	xmm1, [r9 + rcx*8]
	subsd	xmm0, xmm1
.cg_no_jm1:
	# j < ny-1?
	mov	rcx, rsi
	add	rcx, 1
	cmp	rcx, r13
	jge	.cg_no_jp1
	# idx + nz
	mov	rcx, rbx
	add	rcx, r14
	movsd	xmm1, [r9 + rcx*8]
	subsd	xmm0, xmm1
.cg_no_jp1:
	# k > 0?
	cmp	rdx, 1
	jle	.cg_no_km1
	# idx - 1
	mov	rcx, rbx
	sub	rcx, 1
	movsd	xmm1, [r9 + rcx*8]
	subsd	xmm0, xmm1
.cg_no_km1:
	# k < nz-1?
	mov	rcx, rdx
	add	rcx, 1
	cmp	rcx, r14
	jge	.cg_no_kp1
	# idx + 1
	mov	rcx, rbx
	add	rcx, 1
	movsd	xmm1, [r9 + rcx*8]
	subsd	xmm0, xmm1
.cg_no_kp1:
	# Store A[idx]
	movsd	[r10 + rbx*8], xmm0
	# Next k
	inc	rdx
	jmp	.cg_A_x_k_loop
.cg_A_x_next_j:
	inc	rsi
	jmp	.cg_A_x_j_loop
.cg_A_x_next_i:
	inc	rdi
	jmp	.cg_A_x_i_loop
.cg_A_x_done:

	# Step 2: r = b - A(x)
	# r[i] = b[i] - work[i] for i=0..ntotal-1
	# Store in work[ntotal..2*ntotal-1] (rbx = pR)
	mov	rdi, 0
.cg_r_loop:
	cmp	rdi, r11
	jge	.cg_r_done
	# idx = rdi
	movsd	xmm0, [r8 + rdi*8]		# b[idx]
	movsd	xmm1, [r10 + rdi*8]		# A(x)[idx]
	subsd	xmm0, xmm1
	movsd	[rbx + rdi*8], xmm0		# r[idx]
	inc	rdi
	jmp	.cg_r_loop
.cg_r_done:

	# Step 3: p = r
	# Copy work[ntotal..2*ntotal-1] to work[2*ntotal..3*ntotal-1]
	# rbx = pR, rcx = pP
	mov	rdi, 0
.cg_p_init_loop:
	cmp	rdi, r11
	jge	.cg_p_init_done
	movsd	xmm0, [rbx + rdi*8]
	movsd	[rcx + rdi*8], xmm0
	inc	rdi
	jmp	.cg_p_init_loop
.cg_p_init_done:

	# Step 4: rr = dot(r, r)
	movsd	xmm0, [zero]
	mov	rdi, 0
.cg_rr_loop:
	cmp	rdi, r11
	jge	.cg_rr_done
	movsd	xmm1, [rbx + rdi*8]
	mulsd	xmm1, xmm1
	addsd	xmm0, xmm1
	inc	rdi
	jmp	.cg_rr_loop
.cg_rr_done:
	# xmm0 = rr

	# Step 5: CG iteration loop
	# iters times (r15)
	# If iters == 0, return rr
	cmp	r15, 0
	jle	.cg_return

	# xmm0 = rr (current)
	# We need to save rr for the beta computation. Let's use a memory location.
	# Store rr on stack.
	movq	[rsp+8], xmm0		# Save rr on stack (aligned)

.cg_iter_start:
	# q = A(p)
	# p is in rcx (pP), q goes to r10 (pA)
	# Compute A(p) into work[0..ntotal-1]
	# src = rcx, dest = r10
	mov	rdi, 0
.cg_A_p_i_loop:
	cmp	rdi, r12
	jge	.cg_A_p_done
	mov	rax, rdi
	mul	rax, r13
	mul	rax, r14
	mov	rbx, rax
	mov	rsi, 0
.cg_A_p_j_loop:
	cmp	rsi, r13
	jge	.cg_A_p_next_i
	mov	rcx2, rsi
	mul	rcx2, r14
	add	rbx, rcx2
	mov	rdx, 0
.cg_A_p_k_loop:
	cmp	rdx, r14
	jge	.cg_A_p_next_j
	mov	rcx2, rbx
	movsd	xmm2, [rcx + rcx2*8]		# p[idx]
	mulsd	xmm2, [__six]
	cmp	rdi, 1
	jle	.cg_ap_no_im1
	sub	rcx2, r13
	mul	rcx2, r14
	movsd	xmm3, [rcx + rcx2*8]
	subsd	xmm2, xmm3
.cg_ap_no_im1:
	mov	rcx3, rdi
	add	rcx3, 1
	cmp	rcx3, r12
	jge	.cg_ap_no_ip1
	mov	rcx2, rbx
	add	rcx2, r13
	mul	rcx2, r14
	movsd	xmm3, [rcx + rcx2*8]
	subsd	xmm2, xmm3
.cg_ap_no_ip1:
	cmp	rsi, 1
	jle	.cg_ap_no_jm1
	mov	rcx2, rbx
	sub	rcx2, r14
	movsd	xmm3, [rcx + rcx2*8]
	subsd	xmm2, xmm3
.cg_ap_no_jm1:
	mov	rcx3, rsi
	add	rcx3, 1
	cmp	rcx3, r13
	jge	.cg_ap_no_jp1
	mov	rcx2, rbx
	add	rcx2, r14
	movsd	xmm3, [rcx + rcx2*8]
	subsd	xmm2, xmm3
.cg_ap_no_jp1:
	cmp	rdx, 1
	jle	.cg_ap_no_km1
	mov	rcx2, rbx
	sub	rcx2, 1
	movsd	xmm3, [rcx + rcx2*8]
	subsd	xmm2, xmm3
.cg_ap_no_km1:
	mov	rcx3, rdx
	add	rcx3, 1
	cmp	rcx3, r14
	jge	.cg_ap_no_kp1
	mov	rcx2, rbx
	add	rcx2, 1
	movsd	xmm3, [rcx + rcx2*8]
	subsd	xmm2, xmm3
.cg_ap_no_kp1:
	movsd	[r10 + rbx*8], xmm2
	inc	rdx
	jmp	.cg_A_p_k_loop
.cg_A_p_next_j:
	inc	rsi
	jmp	.cg_A_p_j_loop
.cg_A_p_next_i:
	inc	rdi
	jmp	.cg_A_p_i_loop
.cg_A_p_done:

	# alpha = rr / (p.q)
	# p.q = dot(p, q) where p=rcx, q=r10
	movsd	xmm0, [zero]
	mov	rdi, 0
.cg_pq_loop:
	cmp	rdi, r11
	jge	.cg_pq_done
	movsd	xmm1, [rcx + rdi*8]		# p
	movsd	xmm2, [r10 + rdi*8]		# q
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rdi
	jmp	.cg_pq_loop
.cg_pq_done:
	# xmm0 = p.q
	# Load rr from stack
	movsd	xmm1, [rsp+8]		# rr
	divsd	xmm1, xmm0			# alpha = rr / (p.q)
	# xmm1 = alpha

	# x = x + alpha * p
	mov	rdi, 0
.cg_x_update_loop:
	cmp	rdi, r11
	jge	.cg_x_update_done
	movsd	xmm2, [rcx + rdi*8]		# p
	mulsd	xmm2, xmm1			# alpha*p
	movsd	xmm3, [r9 + rdi*8]		# x
	addsd	xmm3, xmm2			# x + alpha*p
	movsd	[r9 + rdi*8], xmm3
	inc	rdi
	jmp	.cg_x_update_loop
.cg_x_update_done:

	# r = r - alpha * q
	mov	rdi, 0
.cg_r_update_loop:
	cmp	rdi, r11
	jge	.cg_r_update_done
	movsd	xmm2, [r10 + rdi*8]		# q
	mulsd	xmm2, xmm1			# alpha*q
	movsd	xmm3, [rbx + rdi*8]		# r
	subsd	xmm3, xmm2			# r - alpha*q
	movsd	[rbx + rdi*8], xmm3
	inc	rdi
	jmp	.cg_r_update_loop
.cg_r_update_done:

	# rr_new = dot(r, r)
	movsd	xmm0, [zero]
	mov	rdi, 0
.cg_rr_new_loop:
	cmp	rdi, r11
	jge	.cg_rr_new_done
	movsd	xmm1, [rbx + rdi*8]
	mulsd	xmm1, xmm1
	addsd	xmm0, xmm1
	inc	rdi
	jmp	.cg_rr_new_loop
.cg_rr_new_done:
	# xmm0 = rr_new

	# beta = rr_new / rr
	movsd	xmm1, [rsp+8]		# old rr
	divsd	xmm0, xmm1			# beta = rr_new / rr
	# xmm0 = beta

	# p = r + beta * p (old p)
	# We need old p. But we're about to overwrite p (rcx).
	# Let's compute p_new[i] = r[i] + beta * p_old[i] and store in rcx.
	mov	rdi, 0
.cg_p_update_loop:
	cmp	rdi, r11
	jge	.cg_p_update_done
	movsd	xmm2, [rcx + rdi*8]		# old p
	mulsd	xmm2, xmm0			# beta * old_p
	movsd	xmm3, [rbx + rdi*8]		# r
	addsd	xmm3, xmm2			# r + beta*old_p
	movsd	[rcx + rdi*8], xmm3
	inc	rdi
	jmp	.cg_p_update_loop
.cg_p_update_done:

	# rr = rr_new
	movsd	[rsp+8], xmm0		# No wait, xmm0 was beta. Let me reload rr_new.
	# I overwrote xmm0 with beta. Let me redo.
	# I need to save rr_new before computing beta.

	# Let me restructure: save rr_new, then compute beta, then store rr_new as new rr.

	# Actually, I already have the issue. Let me fix the flow:
	# After computing rr_new in xmm0, save it to a temp, compute beta, then store rr_new.

	# For now, let me just note this is buggy and fix it.
	# Let me store rr_new in a stack location.

	# I'll add a stack slot for rr_new.
	# [rsp+0] = rr_new (I'll use it)
	# [rsp+8] = rr

	# Let me redo the last part:
	# After .cg_rr_new_done, xmm0 = rr_new
	movsd	[rsp], xmm0		# Save rr_new
	movsd	xmm1, [rsp+8]		# old rr
	movsd	xmm0, [rsp]		# rr_new
	divsd	xmm0, xmm1			# beta
	# Now xmm0 = beta, compute p update
	mov	rdi, 0
.cg_p_update_loop2:
	cmp	rdi, r11
	jge	.cg_p_update_done2
	movsd	xmm2, [rcx + rdi*8]
	mulsd	xmm2, xmm0
	movsd	xmm3, [rbx + rdi*8]
	addsd	xmm3, xmm2
	movsd	[rcx + rdi*8], xmm3
	inc	rdi
	jmp	.cg_p_update_loop2
.cg_p_update_done2:
	movsd	[rsp+8], [rsp]		# rr = rr_new

	# Decrement iters
	dec	r15
	jle	.cg_return

	jmp	.cg_iter_start

.cg_return:
	# Return rr in xmm0
	movsd	xmm0, [rsp+8]
	and	rsp, -32
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	# Constants
	.align 8
__six:
	.quad	0x4018000000000000		# 6.0
zero:
	.quad	0x0000000000000000		# 0.0

	.size	cg, .-cg
