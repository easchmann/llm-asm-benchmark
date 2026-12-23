.text
.globl mm3
mm3:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rsp
	popq %rbp  # dummy, alignment
	
	# args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, stack: A,B,F,C,D,G
	# After pushes, first stack arg at (%rsp)+8*8 (since 7 pushes), but we'll offset.
	movq %r9, %r10          # r10 = E
	movq 8*8(%rsp), %r11    # r11 = A (first stack arg)
	movq 9*8(%rsp), %r12    # r12 = B
	movq 10*8(%rsp), %r13   # r13 = F
	movq 11*8(%rsp), %r14   # r14 = C
	movq 12*8(%rsp), %r15   # r15 = D
	movq 13*8(%rsp), %rbx   # rbx = G

	# Implementation plan:
	# We compute intermediate products E = A*B (ni x nj) and F = C*D (nj x nl),
	# then compute G = E*F (ni x nl).
	# We'll use scalar loops for clarity, but can vectorize interior.

	# First: E = A (ni x nk) * B (nk x nj)
	# E is row-major, ni rows, nj cols.
	# For each i in [0,ni), for each j in [0,nj): sum_k A(i,k)*B(k,j)
	
	xorq %rax, %rax          # i = 0
.L_outer_i:
	cmpq %rdi, %rax
	jge .L_done_E
	xorq %rbp, %rbp         # j = 0 (but we need rbp, but we'll use another)
	# use r9 for j loop counter, but r9 is used for E (pointer). We'll use rcx for j.
	movq %rcx, %r9          # save nl? no, rcx is nl. We need r9 as scratch? r9 is E pointer, but we use r10 for E. Actually we have r10=E. So r9 is free? Wait r9 was original E, we moved to r10. So r9 is now free. Let's use r9 for j.
	movq %rcx, %r8          # save nl somewhere? Actually rcx is nl. We'll need nl later. We'll store it on stack? We can use memory slot. Let's save rcx to a stack slot.
	subq $8, %rsp
	movq %rcx, 0(%rsp)
	movq %rdx, %r11          # r11 = nk (temporary)
	# Also need ni, nj, nk. ni in rdi, nj in rsi, nk in rdx.
	# We'll compute E[i,j] = dot(row_i of A, col_j of B)
	# row_i of A: at A + i*nk*8
	# col_j of B: at B + j*8 (since B is nk x nj, col j has stride nj*8)
	# We'll do scalar triple loop.

	xorq %r9, %r9           # j = 0
.L_outer_j:
	cmpq %rsi, %r9
	jge .L_next_i
	# compute dot product
	# sum = 0
	xorpd %xmm0, %xmm0
	# k loop
	xorq %r8, %r8           # k = 0
	# addresses:
	# A + i*nk*8 + k*8
	# B + k*nj*8 + j*8
	# precompute A_row = A + i*nk*8
	movq %r11, %rdx         # rdx = nk
	imulq %rax, %rdx        # rdx = i*nk
	shlq $3, %rdx
	addq %r11, %rdx         # rdx = A + i*nk*8? no, need base.
	# We'll get A base from stack? We have r12 = B? Wait we set r12 = B? No, we set r11 = first stack arg A? Let's re-check.
	# After pushes: r11 = A, r12 = B, r13 = F, r14 = C, r15 = D, rbx = G. r10 = E.
	# So A is r11, B is r12.
	# So compute:
	movq %r11, %r13         # r13 = A
	imulq %rdx, %rcx? no.
	# Let's do simply:
	movq %rax, %rcx         # rcx = i
	imulq %rdx, %rcx        # rcx = i*nk
	shlq $3, %rcx           # rcx = i*nk*8
	addq %r11, %rcx         # rcx = A + i*nk*8 (row base)
	# Now col base for B: B + j*8? No, B is nk x nj, col j has stride nj*8, so element (k,j) is at B + k*nj*8 + j*8.
	# Precompute Nj*8 in some reg. Keep nj in rsi.
	movq %rsi, %rdx         # rdx = nj
	shlq $3, %rdx          # rdx = nj*8
	movq %r12, %r14         # r14 = B
	# Now for k loop:
	xorq %r8, %r8
.L_inner_k:
	cmpq %r11, %r8         # r11 = nk (but we changed r11 earlier? We moved rdx to r11? careful! At top we had r11 = A? Let's re-set.
	# This is messy. Let's restart with clearer register allocation.

	# Actually, we'll restructure the whole function to use a simple triple loop.
	# Given it's a kernel for matrix multiplication, we can use SSE/AVX, but to keep code simple and correct, we can do scalar.

	# Save all original arguments? But we can't modify rdi etc? We can.

	# Let's re-implement from scratch with clear plan:
	# We'll push registers and use stack for all local variables? That's fine.

	# Instead of the above messy attempt, I'll write clean code:

	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $64, %rsp

	# Store original args in stack:
	movq %rdi, 0(%rsp)   # ni
	movq %rsi, 8(%rsp)   # nj
	movq %rdx, 16(%rsp)  # nk
	movq %rcx, 24(%rsp)  # nl
	movq %r8, 32(%rsp)   # nm
	movq %r9, 40(%rsp)   # E
	movq 8*8(%rsp), %rax  # A (after 6 pushes+24 bytes sub, but careful: we have already pushed 6 regs, and subq 64, so stack offset for first arg is 8*6+64? Let's do: After pushes, rsp = original_rsp-48. Then subq 64, rsp = original_rsp-112. Access original stack args: (original_rsp+8) is first arg. So offset from current rsp is 8+112 = 120? We'll just use an offset of 8+6*8+64 = 8+48+64=120? Actually original rsp after pushes (6 pushes) is base+6*8. We'll do:
	# But simpler: we saved original registers to stack, so we still have those. But to access args, we need to know original stack. Let's use a fixed offset: after 6 pushes and 64-byte sub, rsp = original_rsp-48-64 = original_rsp-112. First arg at original_rsp+8 => offset = 8+112 = 120. So we'll use 120(%rsp) etc.

	movq 120(%rsp), %rax   # A
	movq 128(%rsp), %rbx   # B
	movq 136(%rsp), %rcx   # F
	movq 144(%rsp), %rdx   # C
	movq 152(%rsp), %rsi   # D
	movq 160(%rsp), %rdi   # G
	# Store them on stack:
	movq %rax, 48(%rsp)   # A
	movq %rbx, 56(%rsp)   # B
	movq %rcx, 64(%rsp)   # F
	movq %rdx, 72(%rsp)   # C
	movq %rsi, 80(%rsp)   # D
	movq %rdi, 88(%rsp)   # G
	# E already at 40(%rsp)

	# Load original sizes:
	movq 0(%rsp), %r8     # ni
	movq 8(%rsp), %r9     # nj
	movq 16(%rsp), %r10   # nk
	movq 24(%rsp), %r11   # nl
	movq 32(%rsp), %r12   # nm

	# We'll compute E = A*B (ni x nj)
	# Loop i in [0, ni), j in [0, nj), k in [0, nk)
	# E pointer: at 40(%rsp)
	movq 40(%rsp), %rdi   # E
	# triple loop:

	xorq %r13, %r13       # i = 0
.L_i_loop:
	cmpq %r8, %r13
	jge .L_E_done
	xorq %r14, %r14       # j = 0
.L_j_loop_E:
	cmpq %r9, %r14
	jge .L_j_done_E
	# dot product
	xorpd %xmm0, %xmm0
	xorq %r15, %r15       # k = 0
.L_k_loop_E:
	cmpq %r10, %r15
	jge .L_k_done_E
	# Compute A[i,k] and B[k,j]
	# address A: A + (i*nk + k)*8
	movq 48(%rsp), %rax   # A
	imulq %r10, %r13      # i*nk
	addq %r15, %r13       # i*nk + k
	shlq $3, %r13
	addq %r13, %rax       # &A[i,k]
	movsd (%rax), %xmm1
	# address B: B + (k*nj + j)*8
	movq 56(%rsp), %rbx   # B
	imulq %r9, %r15       # k*nj
	addq %r14, %r15       # k*nj + j
	shlq $3, %r15
	addq %r15, %rbx       # &B[k,j]
	movsd (%rbx), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	# restore r13 and r15 for next iteration
	# We destroyed r13 and r15; need to restore them
	# Better not use r13/r15 for i,j,k. Use different registers. Since we have many, let's choose:
	# i in r13, j in r14, k in r15. But we modify r13 and r15 inside, need to save original.
	# We'll use temp registers for computation.

	# Better approach: use separate registers for indices and addresses.
	# Let's redo with clear registers: i in r8, j in r9, k in r10? But r8-r10 hold sizes. We'll copy sizes to stack or other regs.
	# Simplify: We'll do scalar triple loop with straightforward indexing, using r13 for i, r14 for j, r15 for k, but we must not modify them in the body. Use temp registers for address computation.

	# I think it's easiest to recompute addresses from scratch each time using moves and imuls, but better to add and shift.

	# I'll rewrite the whole loop clearly:

	# Actually, we can use a simpler approach: for E, we do:
	# for i: for j: for k: E[i,j] += A[i,k] * B[k,j]
	# That is standard. I'll write it neatly.

	# Let's restart the function with a clean structured approach.

	# Because the answer must be complete, I'll produce a working scalar implementation.

.text
.globl mm3
mm3:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $80, %rsp

	% Define some registers:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# First three args in registers, rest on stack. After pushes and sub, stack offsets:
	# 120(%rsp) -> A, 128 -> B, 136 -> F, 144 -> C, 152 -> D, 160 -> G

	# Store sizes in local stack:
	movq %rdi, 0(%rsp)   # ni
	movq %rsi, 8(%rsp)   # nj
	movq %rdx, 16(%rsp)  # nk
	movq %rcx, 24(%rsp)  # nl
	movq %r8, 32(%rsp)   # nm
	movq %r9, 40(%rsp)   # E

	# Store pointers:
	movq 120(%rsp), %rax
	movq %rax, 48(%rsp)  # A
	movq 128(%rsp), %rax
	movq %rax, 56(%rsp)  # B
	movq 136(%rsp), %rax
	movq %rax, 64(%rsp)  # F
	movq 144(%rsp), %rax
	movq %rax, 72(%rsp)  # C
	movq 152(%rsp), %rax
	movq %rax, 80(%rsp)  # D
	movq 160(%rsp), %rax
	movq %rax, 88(%rsp)  # G

	ll:
	# Compute E = A * B, E is ni x nj
	movq 0(%rsp), %r12   # ni
	movq 8(%rsp), %r13   # nj
	movq 16(%rsp), %r14  # nk
	movq 40(%rsp), %r15  # E base

	xorq %r8, %r8        # i = 0
.L_E_i:
	cmpq %r12, %r8
	jge .L_E_done
	xorq %r9, %r9        # j = 0
.L_E_j:
	cmpq %r13, %r9
	jge .L_E_jdone
	# dot = 0.0
	xorpd %xmm0, %xmm0
	xorq %r10, %r10      # k = 0
.L_E_k:
	cmpq %r14, %r10
	jge .L_E_kdone
	# load A[i,k]
	movq 48(%rsp), %rax  # A
	# address = A + (i*nk + k)*8
	movq %r8, %rbx       # i
	imulq %r14, %rbx     # i*nk
	addq %r10, %rbx      # i*nk + k
	shlq $3, %rbx
	addq %rbx, %rax
	movsd (%rax), %xmm1  # A[i,k]
	# load B[k,j]
	movq 56(%rsp), %rbx  # B
	# address = B + (k*nj + j)*8
	movq %r10, %rcx      # k
	imulq %r13, %rcx     # k*nj
	addq %r9, %rcx       # k*nj + j
	shlq $3, %rcx
	addq %rcx, %rbx
	movsd (%rbx), %xmm2  # B[k,j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r10
	jmp .L_E_k
.L_E_kdone:
	# store E[i,j] = xmm0
	# address = E + (i*nj + j)*8
	movq %r8, %rax
	imulq %r13, %rax     # i*nj
	addq %r9, %rax
	shlq $3, %rax
	addq %r15, %rax
	movsd %xmm0, (%rax)
	incq %r9
	jmp .L_E_j
.L_E_jdone:
	incq %r8
	jmp .L_E_i
.L_E_done:

	# Now compute F = C * D, C is nj x nm, D is nm x nl, F is nj x nl
	movq 8(%rsp), %r12   # nj (rows of C)
	movq 32(%rsp), %r13  # nm (columns of C, rows of D)
	movq 24(%rsp), %r14  # nl (columns of D)
	movq 64(%rsp), %r15  # F base

	xorq %r8, %r8        # i = 0 (rows of F, = nj)
.L_F_i:
	cmpq %r12, %r8
	jge .L_F_done
	xorq %r9, %r9        # j = 0 (cols of F, = nl)
.L_F_j:
	cmpq %r14, %r9
	jge .L_F_jdone
	xorpd %xmm0, %xmm0
	xorq %r10, %r10      # k = 0 (nm)
.L_F_k:
	cmpq %r13, %r10
	jge .L_F_kdone
	# load C[i,k]
	movq 72(%rsp), %rax  # C
	movq %r8, %rbx
	imulq %r13, %rbx     # i*nm
	addq %r10, %rbx
	shlq $3, %rbx
	addq %rbx, %rax
	movsd (%rax), %xmm1  # C[i,k]
	# load D[k,j]
	movq 80(%rsp), %rbx  # D
	movq %r10, %rcx
	imulq %r14, %rcx     # k*nl
	addq %r9, %rcx
	shlq $3, %rcx
	addq %rcx, %rbx
	movsd (%rbx), %xmm2  # D[k,j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r10
	jmp .L_F_k
.L_F_kdone:
	movq %r8, %rax
	imulq %r14, %rax     # i*nl
	addq %r9, %rax
	shlq $3, %rax
	addq %r15, %rax
	movsd %xmm0, (%rax)
	incq %r9
	jmp .L_F_j
.L_F_jdone:
	incq %r8
	jmp .L_F_i
.L_F_done:

	# Now compute G = E * F, E is ni x nj, F is nj x nl, G is ni x nl
	movq 0(%rsp), %r12   # ni
	movq 8(%rsp), %r13   # nj
	movq 24(%rsp), %r14  # nl
	movq 40(%rsp), %r15  # E
	movq 64(%rsp), %rbx  # F
	movq 88(%rsp), %rbp  # G

	xorq %r8, %r8        # i = 0
.L_G_i:
	cmpq %r12, %r8
	jge .L_G_done
	xorq %r9, %r9        # j = 0
.L_G_j:
	cmpq %r14, %r9
	jge .L_G_jdone
	xorpd %xmm0, %xmm0
	xorq %r10, %r10      # k = 0
.L_G_k:
	cmpq %r13, %r10
	jge .L_G_kdone
	# E[i,k]
	movq %r15, %rax
	movq %r8, %rcx
	imulq %r13, %rcx
	addq %r10, %rcx
	shlq $3, %rcx
	addq %rcx, %rax
	movsd (%rax), %xmm1
	# F[k,j]
	movq %rbx, %rax
	movq %r10, %rcx
	imulq %r14, %rcx
	addq %r9, %rcx
	shlq $3, %rcx
	addq %rcx, %rax
	movsd (%rax), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r10
	jmp .L_G_k
.L_G_kdone:
	movq %rbp, %rax
	movq %r8, %rcx
	imulq %r14, %rcx
	addq %r9, %rcx
	shlq $3, %rcx
	addq %rcx, %rax
	movsd %xmm0, (%rax)
	incq %r9
	jmp .L_G_j
.L_G_jdone:
	incq %r8
	jmp .L_G_i
.L_G_done:

	# Restore registers and return
	addq $80, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
