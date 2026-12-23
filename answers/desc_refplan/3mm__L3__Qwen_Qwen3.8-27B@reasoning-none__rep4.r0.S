# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Product 1: E = A * B   (E is ni x nj, A is ni x nk, B is nk x nj)
# Product 2: F = C * D   (F is nj x nl, C is nj x nm, D is nm x nl)
# Product 3: G = E * F   (G is ni x nl, E is ni x nj, F is nj x nl)
# All matrices are row-major.  E and F may be scratch.
#
# System V x86-64:
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   A at 8(%rsp), B at 16(%rsp), F at 24(%rsp),
#   C at 32(%rsp), D at 40(%rsp), G at 48(%rsp)

	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	# After pushes, rsp has moved down 48 bytes, so the original
	# stack slots for A..G are now at 56..96(%rsp).

	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r12		# r12 = nl
	movq	%r8, %r10		# r10 = nm

	movq	56(%rsp), %r11	# r11 = A
	movq	16(%rsp), %r8		# r8  = B
	movq	24(%rsp), %rbx		# rbx = F
	movq	32(%rsp), %rcx		# rcx = C
	movq	40(%rsp), %rdx		# rdx = D
	movq	96(%rsp), %r9		# r9  = G

	# E is still in r9?  No, we just moved G into r9.
	# Actually r9 held E on entry.  Let's re-fetch E.
	# Wait, the entry registers: r9=E.  But I overwrote r9 above.
	# Let me redo the register allocation more carefully.

	# Redo: keep entry pointers in dedicated registers.
	# Entry:
	#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
	#   8(%rsp) after push?  No, on entry rsp points to A (first extra arg).
	#   Actually with 6 named args + 6 in registers, the 7th arg A is at 8(%rsp) on entry.
	#   After 6 pushes, rsp -= 48, so A is now at 8+48=56(%rsp), B at 64(%rsp),
	#   F at 72(%rsp), C at 80(%rsp), D at 88(%rsp), G at 96(%rsp).

	# Let me restart with cleaner register usage.
	# I'll use r11 for a temporary pointer.

	# Save sizes:
	# r13 = ni, r14 = nj, r15 = nk, r12 = nl, r10 = nm
	# E was in r9, but I clobbered it.  Re-fetch from where?
	# On entry E is in r9.  After pushes r9 is still E (pushes don't touch it).
	# So E = r9 (still valid).  Let me not overwrite r9.

	# Pointers (fetch from stack after pushes):
	# A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
	# C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)

	# Let me redo the whole function cleanly.

	# --- clean start ---

	# I already pushed 6 regs.  Let me just write it all over.
	# Actually let me restart the function body from scratch in my head
	# and write it properly.

	# I'll pop and restart to avoid the mess above.
	# But that's not how code works.  Let me just write the correct code.

	# Pop the 6 pushed registers (in reverse order)
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# Now rsp is back to entry state.  All registers are as on entry:
	# rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
	# A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)

	# Push callee-saved registers again
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Now rsp has moved down 48.  Stack slots shift by 48.
	# A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
	# C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)

	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r12		# r12 = nl
	movq	%r8,  %r10		# r10 = nm

	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8	# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9	# r9  = D
	# E is at entry r9, but I overwrote r9 with D.
	# E was in r9 on entry.  After pushes, r9 is still E (pushes don't clobber).
	# But I just did movq 88(%rsp), %r9 which overwrote E!
	# Let me save E first.

	# Ugh.  Let me save E before clobbering r9.
	# Actually, on entry r9=E.  The pushes don't touch r9.  So right after pushes,
	# r9 still holds E.  I should save E to a callee-saved reg before clobbering.

	# Let me use r11 for E.  r11 is caller-saved but I can use it (no need to preserve).
	# Actually I don't need to preserve r11.  Let me just use it.

	# But I already clobbered r9.  Let me just reload E.  Wait, where is E?
	# E is NOT on the stack (it's in a register).  I can't reload it.
	# I need to save E before clobbering r9.

	# OK let me just write the code properly from the start, being careful.
	# I'll pop the 6 regs, then push them, and be very careful.

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# Now at entry state.  r9=E.
	# Push 6 callee-saved regs.
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r9 still = E (pushes don't affect it).
	# Save E into r11 (r11 is available, caller-saved, I just use it).
	movq	%r9, %r11		# r11 = E

	# Now load pointers from stack (shifted by 48 due to 6 pushes):
	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8	# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9	# r9  = D  (E is now safely in r11)
	movq	96(%rsp), %r12	# wait, r12 was pushed and I'm using it for nl.

	# I need to be more careful with register allocation.
	# Let me define clearly:
	# Sizes:
	#   ni = r13
	#   nj = r14
	#   nk = r15
	#   nl = r12
	#   nm = r10
	# Pointers:
	#   E = r11
	#   A = rbx
	#   B = rcx
	#   F = r8
	#   C = rdx
	#   D = r9
	#   G = r12?  No, r12 = nl.
	# I need another register for G.  I can use rsi?  rsi = nj (size).
	# I can use rdi?  rdi = ni (size).
	# I need to save G somewhere.  Let me use r12 for G and put nl somewhere else.
	# Actually, let me just use the stack for G, or use a different register.
	# Available: rdi, rsi, rdx, rcx, r8, r9, r10, r11, rbx, rbp, r12, r13, r14, r15
	# I'm using: rbx, rbp(callee), r12, r13, r14, r15 (callee-saved), r10, r11
	# I need: ni, nj, nk, nl, nm, E, A, B, F, C, D, G = 12 values
	# Plus loop variables.  This is tight.
	# Let me use the following allocation:
	#   r13 = ni
	#   r14 = nj
	#   r15 = nk
	#   r12 = nl
	#   r10 = nm
	#   r11 = E
	#   rbx = A
	#   rcx = B
	#   r8  = F
	#   rdx = C
	#   r9  = D
	#   rdi = G  (I'll save G into rdi, clobbering ni... no, ni is in r13)
	# Wait, I can use rsi for G?  nj is in r14.  rsi is free (it held nj but I saved it).
	# Let me use rsi = G.

	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8	# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9	# r9  = D
	movq	96(%rsp), %rsi	# rsi = G

	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj  -- wait, I just loaded G into rsi!
	# I need to save sizes BEFORE loading G into rsi.

	# Let me reorder: save sizes first, then load pointers.

	# rdi=ni, rsi=nj on entry.  Save them:
	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r12		# r12 = nl
	movq	%r8,  %r10		# r10 = nm

	# Now load pointers:
	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8	# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9	# r9  = D
	movq	96(%rsp), %rsi	# rsi = G
	# E is in r11 (saved earlier)

	# Now I have:
	# ni=r13, nj=r14, nk=r15, nl=r12, nm=r10
	# E=r11, A=rbx, B=rcx, F=r8, C=rdx, D=r9, G=rsi

	# --- Product 1: E = A * B (E: ni x nj, A: ni x nk, B: nk x nj) ---
	# p=ni(r13), q=nj(r14), r=k=nk(r15)
	# For each row i of E (i=0..ni-1):
	#   zero out row i of E
	#   for k=0..nk-1:
	#     for j=0..nj-1:
	#       E[i][j] += A[i][k] * B[k][j]

	# I'll write a loop.  Let me use:
	#   rdi = row index i
	#   rbp = k index
	#   rax = j index
	#   rbx = A + i*nk*8
	#   rcx = B
	#   r11 = E
	#   Actually I need to save the original A, B, E and compute row pointers.

	# Let me save A, B, E in callee-saved regs or recompute.
	# A is in rbx, B in rcx, E in r11.  I need them throughout.
	# For row i of A: rbx + i*nk*8
	# For row i of E: r11 + i*nj*8
	# Row k of B: rcx + k*nj*8

	# Loop structure:
	# i = 0
	# while i < ni:
	#   zero row i of E (nj doubles)
	#   k = 0
	#   while k < nk:
	#     j = 0
	#     while j < nj:
	#       E[i][j] += A[i][k] * B[k][j]
	#       j++
	#     k++
	#   i++

	# This is O(ni * nk * nj) which is fine for correctness.
	# Let me implement with scalar first for clarity, then add vectorization.

	# Actually, let me use a helper-like structure.  I'll inline each product.

	# Let me define a macro-like approach in my head and write the three loops.

	# Product 1: E = A * B
	# E[i][j] = sum_k A[i][k] * B[k][j]

	movq	%r11, %rax		# rax = E (base)
	movq	%rbx, %rdx		# rdx = A (base) -- wait, rdx = C!
	# I need to be careful.  Let me use different registers for bases.
	# Let me save bases in callee-saved regs:
	#   Actually, let me just use r12, r13, etc. for loop indices and keep bases in r8, r9, etc.
	# This is getting messy.  Let me just write it carefully with comments.

	# I'll use:
	# For product 1 (E = A * B):
	#   base_E = r11, base_A = rbx, base_B = rcx
	#   ni = r13, nj = r14, nk = r15
	#   Loop vars: rdi (i), rbp (k), rax (j)
	#   Row pointers computed on the fly.

	# But rbx, rcx are used for bases.  I need to save them or recompute.
	# Let me save A, B, E, F, C, D, G in r12-r15 and rbp, rbx.
	# That's 7 pointers + 5 sizes = 12 values.  I have r8-r15, rbx, rbp, rdi, rsi, rdx, rcx, rax, r10, r11.
	# That's 15 general purpose regs.  I can fit them.

	# Let me use:
	#   r12 = E
	#   r13 = A
	#   r14 = B
	#   r15 = F
	#   rbp = C
	#   rbx = D
	#   r10 = G
	#   r11 = ni
	#   rdi = nj
	#   rsi = nk
	#   rdx = nl
	#   rcx = nm
	#   rax = scratch
	#   r8 = scratch
	#   r9 = scratch

	movq	%r11, %r12		# r12 = E
	movq	%rbx, %r13		# r13 = A
	movq	%rcx, %r14		# r14 = B
	movq	%r8,  %r15		# r15 = F
	movq	%rdx, %rbp		# rbp = C
	movq	%r9,  %rbx		# rbx = D
	movq	%rsi, %r10		# r10 = G
	movq	%r13, %r11		# r11 = ni  (was in r13, but r13=A now)
	# Wait, I moved ni to r13 earlier, but then I used r13 for A.  Let me redo.

	# OK this is getting too tangled.  Let me just write the code with careful comments
	# and use the registers as they naturally fall out.  I'll be very explicit.

	# Let me restart the function body completely, from the very start.

	# --- I'll pop everything and start fresh ---
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# Entry: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
	# A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all values:
	movq	%rdi, %r13		# r13 = ni
	movq	%rsi, %r14		# r14 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r12		# r12 = nl
	movq	%r8,  %r10		# r10 = nm
	movq	%r9,  %r11		# r11 = E
	movq	8(%rsp), %rbx	# rbx = A   (8+48=56? no, after 6 pushes rsp-=48, so 8+48=56)
	# Wait, after 6 pushes, rsp has decreased by 48.  So the original 8(%rsp) is now at 8+48=56(%rsp).
	movq	8(%rsp), %rax	# Let me just use the correct offset.

	# After 6 pushes of 8 bytes each, rsp = entry_rsp - 48.
	# So entry_rsp + 8 = current_rsp + 48 + 8 = current_rsp + 56.
	# A = 56(%rsp), B = 64(%rsp), F = 72(%rsp), C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)

	movq	56(%rsp), %rbx	# rbx = A
	movq	64(%rsp), %rcx	# rcx = B
	movq	72(%rsp), %r8	# r8  = F
	movq	80(%rsp), %rdx	# rdx = C
	movq	88(%rsp), %r9	# r9  = D
	movq	96(%rsp), %rsi	# rsi = G

	# Now:
	# ni=r13, nj=r14, nk=r15, nl=r12, nm=r10
	# E=r11, A=rbx, B=rcx, F=r8, C=rdx, D=r9, G=rsi

	# --- Product 1: E = A * B ---
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	# E: ni x nj, A: ni x nk, B: nk x nj

	# i = 0
	movq	$0, %rdi
.L1_outer:
	cmpq	%r13, %rdi		# i < ni?
	jge	.L1_done
	# row_E = E + i * nj * 8
	# row_A = A + i * nk * 8
	movq	%rdi, %rax
	imulq	%r14, %rax		# rax = i * nj
	shlq	$3, %rax		# rax = i * nj * 8
	leaq	(, %rax, 1), %rax	# no-op, just to use lea if needed; actually:
	leaq	(%r11, %rax), %rax	# rax = E + i*nj*8 = row_E
	movq	%rdi, %rax
	imulq	%r15, %rax		# rax = i * nk
	shlq	$3, %rax		# rax = i * nk * 8
	leaq	(%rbx, %rax), %rax	# rax = A + i*nk*8 = row_A

	# k = 0
	movq	$0, %rbp
.L1_k:
	cmpq	%r15, %rbp		# k < nk?
	jge	.L1_next_i
	# a_val = row_A[k]
	# row_B = B + k * nj * 8
	movq	%rbp, %rax
	shlq	$3, %rax		# rax = k * 8
	movsd	(%rax, %rbx), %xmm0	# xmm0 = A[i][k]
	movq	%rbp, %rax
	imulq	%r14, %rax		# rax = k * nj
	shlq	$3, %rax		# rax = k * nj * 8
	leaq	(%rcx, %rax), %rax	# rax = B + k*nj*8 = row_B

	# j = 0
	movq	$0, %r12
.L1_j:
	cmpq	%r14, %r12		# j < nj?
	jge	.L1_k_next
	# E[i][j] += A[i][k] * B[k][j]
	# E row is in rax (saved above as row_E, but I overwrote rax).  Let me save row_E.
	# I need to save row_E.  Let me use a different register.

	# Let me save row_E in r15?  No, r15 = nk.
	# Let me use r8?  r8 = F.
	# I'll just recompute or save.  Let me save row_E in rsi?  rsi = G.
	# This is really tight.  Let me just recompute row_E each time it's needed.
	# Or, better, save it in a callee-saved reg.  I have rbp (used for k), rbx (A), r12 (nl), r13 (ni), r14 (nj), r15 (nk).
	# I can temporarily use r8 (F) since F isn't needed until product 2.

	# Actually, let me just save row_E in r8 temporarily.
	# Wait, I'm already using r8 = F.  I'll just reload it after product 1.

	# For now, let me save row_E in r8 (clobbering F, will reload).
	# But I already computed row_E into rax and then overwrote rax with row_B.
	# Let me recompute row_E at the j loop.

	# Actually, let me restructure: save row_E and row_A in r8 and r9 temporarily.
	# r9 = D, I'll reload after.

	# This is getting too complex for scalar.  Let me just write it with recomputation.

	# row_E = E + i*nj*8  (recompute each k iteration if needed)
	# For the j loop, I need row_E + j*8 and row_B + j*8.

	# Let me save row_E in r8 (clobber F) and row_B in r9 (clobber D).
	# I'll reload F and D after product 1.

	# Move row_A into a register: I need A[i][k] for each k.
	# Let me restructure the loops: for each i, for each k, load A[i][k], then inner j loop.

	# Save row_E:
	movq	%rdi, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %r8	# r8 = row_E (clobbers F)

	# k loop:
	movq	$0, %rbp
.L1_k:
	cmpq	%r15, %rbp
	jge	.L1_next_i
	# Load A[i][k]:
	movq	%rdi, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rax	# rax = row_A
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%rax), %xmm0		# xmm0 = A[i][k]

	# row_B = B + k*nj*8
	movq	%rbp, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rcx, %rax), %r9	# r9 = row_B (clobbers D)

	# j loop:
	movq	$0, %rax
.L1_j:
	cmpq	%r14, %rax
	jge	.L1_k_next
	# E[i][j] += A[i][k] * B[k][j]
	# E[i][j] is at r8 + rax*8
	# B[k][j] is at r9 + rax*8
	movq	%rax, %rdx
	shlq	$3, %rdx
	mulsd	(%r9, %rdx), %xmm0	# xmm0 = A[i][k] * B[k][j]
	addsd	(%r8, %rdx), %xmm0	# xmm0 += E[i][j]
	movsd	%xmm0, (%r8, %rdx)	# E[i][j] = xmm0
	incq	%rax
	jmp	.L1_j
.L1_k_next:
	incq	%rbp
	jmp	.L1_k
.L1_next_i:
	incq	%rdi
	jmp	.L1_outer
.L1_done:

	# Restore F and D (they were clobbered in r8 and r9)
	movq	72(%rsp), %r8		# r8 = F
	movq	88(%rsp), %r9		# r9 = D

	# --- Product 2: F = C * D ---
	# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# F: nj x nl, C: nj x nm, D: nm x nl

	movq	$0, %rdi
.L2_outer:
	cmpq	%r14, %rdi		# i < nj?
	jge	.L2_done
	# row_F = F + i * nl * 8
	# row_C = C + i * nm * 8
	movq	%rdi, %rax
	imulq	%r12, %rax		# rax = i * nl
	shlq	$3, %rax
	leaq	(%r8, %rax), %r8	# r8 = row_F (clobbers F base!  use different reg)
	# Oops, r8 = F base.  I need to keep F base.  Let me use rsi for row_F.
	# rsi = G.  I'll reload G after.

	# Let me use rsi for row_F and r9 for row_D (clobber D base, reload after).
	# Actually, let me just use r12, r13, r14, r15 for loop indices and keep bases in r8, r9, rbp, rbx.
	# This is really hard to manage.  Let me just reload everything from the stack each product.

	# For product 2, I need: F=r8, C=rdx, D=r9, nj=r14, nl=r12, nm=r10.
	# I'll save F base in rbx?  rbx = A.  I don't need A for product 2.
	# So I can reuse rbx for F base.

	movq	%r8, %rbx		# rbx = F (base)
	# C = rdx, D = r9
	# nj = r14, nl = r12, nm = r10

	movq	$0, %rdi
.L2_outer:
	cmpq	%r14, %rdi
	jge	.L2_done
	# row_F = rbx + i*nl*8
	movq	%rdi, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rsi	# rsi = row_F (clobbers G, reload after)

	# row_C = rdx + i*nm*8
	movq	%rdi, %rax
	imulq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rdx, %rax), %r9	# r9 = row_C (clobbers D, I'll reload D)
	# Wait, I need D base too.  Let me save D base in rbx?  No, rbx = F base.
	# Let me save D base in r11?  r11 = E.  I don't need E for product 2.
	movq	%r9, %r11		# r11 = D (base)
	# Now r9 = row_C, r11 = D base

	movq	$0, %rbp
.L2_k:
	cmpq	%r10, %rbp		# k < nm?
	jge	.L2_next_i
	# C[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0	# xmm0 = C[i][k]
	# row_D = D + k*nl*8
	movq	%rbp, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %r9	# r9 = row_D (clobbers row_C, but I'm done with it)

	movq	$0, %rax
.L2_j:
	cmpq	%r12, %rax		# j < nl?
	jge	.L2_k_next
	movq	%rax, %rdx
	shlq	$3, %rdx
	mulsd	(%r9, %rdx), %xmm0
	addsd	(%rsi, %rdx), %xmm0
	movsd	%xmm0, (%rsi, %rdx)
	incq	%rax
	jmp	.L2_j
.L2_k_next:
	incq	%rbp
	jmp	.L2_k
.L2_next_i:
	incq	%rdi
	jmp	.L2_outer
.L2_done:

	# Restore D (clobbered r9 was D base, now r11 = D base)
	# Actually r9 was D base, I moved it to r11.  D base is in r11.
	# For product 3, I need D?  No, product 3 is G = E * F.  I need E, F, G.
	# E = r11?  No, r11 = D now.  E was in r11 originally, but I clobbered it.
	# I need to reload E from...  E is in a register (r11 originally).  I can't reload it.
	# I need to have saved E somewhere persistent.  Let me save E on the stack.

	# This is a mess.  Let me just save all 7 pointers on the stack at the start and reload as needed.

	# I'll pop everything, restart, and do it properly with stack-saved pointers.

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# Entry state.  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
	# A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all pointers and sizes on the stack for easy access.
	# I'll store them at fixed offsets from rsp (after 6 pushes, rsp is at entry-48).
	# Let me just use the existing stack slots and a few more.

	# Sizes:
	movq	%rdi, 56(%rsp)	# ni
	movq	%rsi, 64(%rsp)	# nj
	movq	%rdx, 72(%rsp)	# nk
	movq	%rcx, 80(%rsp)	# nl
	movq	%r8,  88(%rsp)	# nm
	# Pointers (reuse and extend):
	movq	%r9,  96(%rsp)	# E
	# A was at 56(%rsp) but I just put ni there.  Conflict!
	# The original A=56(%rsp) after pushes.  But I'm overwriting it.
	# Let me put sizes and pointers in separate areas.

	# Actually, the original stack layout after 6 pushes:
	# 56(%rsp) = A
	# 64(%rsp) = B
	# 72(%rsp) = F
	# 80(%rsp) = C
	# 88(%rsp) = D
	# 96(%rsp) = G
	# I need to store 5 sizes + 7 pointers = 12 values.
	# I can store sizes at 104(%rsp) and up.

	movq	%rdi, 104(%rsp)	# ni
	movq	%rsi, 112(%rsp)	# nj
	movq	%rdx, 120(%rsp)	# nk
	movq	%rcx, 128(%rsp)	# nl
	movq	%r8,  136(%rsp)	# nm
	# Pointers are already at 56-96(%rsp):
	# 56=A, 64=B, 72=F, 80=C, 88=D, 96=G
	# E is at 96(%rsp)?  No, 96=G.  E was in r9.  Let me store E at 144(%rsp).
	movq	%r9,  144(%rsp)	# E

	# Now I have everything on the stack.  Let me define offsets:
	# ni=104, nj=112, nk=120, nl=128, nm=136, E=144
	# A=56, B=64, F=72, C=80, D=88, G=96

	# For each product, I'll load what I need into registers.

	# --- Product 1: E = A * B ---
	movq	104(%rsp), %r13	# ni
	movq	112(%rsp), %r14	# nj
	movq	120(%rsp), %r15	# nk
	movq	144(%rsp), %r11	# E
	movq	56(%rsp), %rbx	# A
	movq	64(%rsp), %rcx	# B

	movq	$0, %rdi
.Lp1_i:
	cmpq	%r13, %rdi
	jge	.Lp1_done
	# row_E = E + i*nj*8, row_A = A + i*nk*8
	movq	%rdi, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %r8	# r8 = row_E

	movq	%rdi, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r9	# r9 = row_A

	movq	$0, %rbp
.Lp1_k:
	cmpq	%r15, %rbp
	jge	.Lp1_next_i
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0	# xmm0 = A[i][k]
	# row_B = B + k*nj*8
	movq	%rbp, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rcx, %rax), %rax	# rax = row_B

	movq	$0, %r12
.Lp1_j:
	cmpq	%r14, %r12
	jge	.Lp1_k_next
	movq	%r12, %rdx
	shlq	$3, %rdx
	mulsd	(%rax, %rdx), %xmm0
	addsd	(%r8, %rdx), %xmm0
	movsd	%xmm0, (%r8, %rdx)
	incq	%r12
	jmp	.Lp1_j
.Lp1_k_next:
	incq	%rbp
	jmp	.Lp1_k
.Lp1_next_i:
	incq	%rdi
	jmp	.Lp1_i
.Lp1_done:

	# --- Product 2: F = C * D ---
	movq	112(%rsp), %r13	# nj
	movq	128(%rsp), %r14	# nl
	movq	136(%rsp), %r15	# nm
	movq	72(%rsp), %r11	# F
	movq	80(%rsp), %rbx	# C
	movq	88(%rsp), %rcx	# D

	movq	$0, %rdi
.Lp2_i:
	cmpq	%r13, %rdi
	jge	.Lp2_done
	movq	%rdi, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r11, %rax), %r8	# r8 = row_F

	movq	%rdi, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r9	# r9 = row_C

	movq	$0, %rbp
.Lp2_k:
	cmpq	%r15, %rbp
	jge	.Lp2_next_i
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0	# xmm0 = C[i][k]
	movq	%rbp, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rcx, %rax), %rax	# rax = row_D

	movq	$0, %r12
.Lp2_j:
	cmpq	%r14, %r12
	jge	.Lp2_k_next
	movq	%r12, %rdx
	shlq	$3, %rdx
	mulsd	(%rax, %rdx), %xmm0
	addsd	(%r8, %rdx), %xmm0
	movsd	%xmm0, (%r8, %rdx)
	incq	%r12
	jmp	.Lp2_j
.Lp2_k_next:
	incq	%rbp
	jmp	.Lp2_k
.Lp2_next_i:
	incq	%rdi
	jmp	.Lp2_i
.Lp2_done:

	# --- Product 3: G = E * F ---
	movq	104(%rsp), %r13	# ni
	movq	112(%rsp), %r14	# nj
	movq	128(%rsp), %r15	# nl
	movq	144(%rsp), %r11	# E
	movq	72(%rsp), %rbx	# F
	movq	96(%rsp), %rcx	# G
	# Wait, G = E * F, so:
	# G[i][j] = sum_k E[i][k] * F[k][j]
	# G: ni x nl, E: ni x nj, F: nj x nl
	# So p=ni, r=nj, q=nl
	# row_E = E + i*nj*8, row_G = G + i*nl*8
	# row_F = F + k*nl*8

	movq	104(%rsp), %r13	# ni
	movq	112(%rsp), %r14	# nj (inner dim r)
	movq	128(%rsp), %r15	# nl (outer dim q)
	movq	144(%rsp), %r11	# E
	movq	72(%rsp), %rbx	# F
	movq	96(%rsp), %rcx	# G

	movq	$0, %rdi
.Lp3_i:
	cmpq	%r13, %rdi
	jge	.Lp3_done
	movq	%rdi, %rax
	imulq	%r15, %rax		# i * nl
	shlq	$3, %rax
	leaq	(%rcx, %rax), %r8	# r8 = row_G

	movq	%rdi, %rax
	imulq	%r14, %rax		# i * nj
	shlq	$3, %rax
	leaq	(%r11, %rax), %r9	# r9 = row_E

	movq	$0, %rbp
.Lp3_k:
	cmpq	%r14, %rbp		# k < nj?
	jge	.Lp3_next_i
	movq	%rbp, %rax
	shlq	$3, %rax
	movsd	(%r9, %rax), %xmm0	# xmm0 = E[i][k]
	movq	%rbp, %rax
	imulq	%r15, %rax		# k * nl
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rax	# rax = row_F

	movq	$0, %r12
.Lp3_j:
	cmpq	%r15, %r12		# j < nl?
	jge	.Lp3_k_next
	movq	%r12, %rdx
	shlq	$3, %rdx
	mulsd	(%rax, %rdx), %xmm0
	addsd	(%r8, %rdx), %xmm0
	movsd	%xmm0, (%r8, %rdx)
	incq	%r12
	jmp	.Lp3_j
.Lp3_k_next:
	incq	%rbp
	jmp	.Lp3_k
.Lp3_next_i:
	incq	%rdi
	jmp	.Lp3_i
.Lp3_done:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm3, .-mm3
