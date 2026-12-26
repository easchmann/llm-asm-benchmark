	.text
	.globl gemver
	.type gemver, @function
	.align 16

gemver:
	# Save callee-saved registers and set up stack
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $80, %rsp

	# At this point:
	# rsp+0: saved rbx
	# rsp+8: saved r12
	# rsp+16: saved r13
	# rsp+24: saved r14
	# rsp+32: saved r15
	# Original args (after 5 pushes + 80 sub = 120 bytes from original rsp):
	# Original rsp+0 = rdi = n
	# Original rsp+8 = rsi = A
	# Original rsp+16 = rdx = u1
	# Original rsp+24 = rcx = v1
	# Original rsp+32 = r8 = u2
	# Original rsp+40 = r9 = v2
	# Original rsp+48 = xmm0 = alpha
	# Original rsp+56 = xmm1 = beta
	# Original rsp+64 = stack[0] = w
	# Original rsp+72 = stack[1] = x
	# Original rsp+80 = stack[2] = y
	# Original rsp+88 = stack[3] = z
	#
	# Current rsp = original_rsp - 120
	# So original_rsp + k = current_rsp + 120 + k
	#
	# n = [original rsp+0] = [current rsp + 120]
	# A = [original rsp+8] = [current rsp + 128]
	# u1 = [original rsp+16] = [current rsp + 136]
	# v1 = [original rsp+24] = [current rsp + 144]
	# u2 = [original rsp+32] = [current rsp + 152]
	# v2 = [original rsp+40] = [current rsp + 160]
	# alpha = [original rsp+48] = [current rsp + 168] (but it's in xmm0)
	# beta = [original rsp+56] = [current rsp + 176] (but it's in xmm1)
	# w = [original rsp+64] = [current rsp + 184]
	# x = [original rsp+72] = [current rsp + 192]
	# y = [original rsp+80] = [current rsp + 200]
	# z = [original rsp+88] = [current rsp + 208]

	# Load arguments from stack
	mov 120(%rsp), %r14       # r14 = n
	mov 128(%rsp), %rsi       # rsi = A (already in rsi, but reload for clarity)
	mov 136(%rsp), %rdx       # rdx = u1 (already in rdx)
	mov 144(%rsp), %rcx       # rcx = v1 (already in rcx)
	mov 152(%rsp), %r8        # r8 = u2 (already in r8)
	mov 160(%rsp), %r9        # r9 = v2 (already in r9)
	mov 184(%rsp), %r10       # r10 = w
	mov 192(%rsp), %r11       # r11 = x
	mov 200(%rsp), %rbx       # rbx = y
	mov 208(%rsp), %r12       # r12 = z
	movsd 168(%rsp), %xmm0    # alpha (reload from stack to be safe)
	movsd 176(%rsp), %xmm1    # beta

	# Compute n & -4 for vector loop bounds
	mov %r14, %r15
	andq $-4, %r15             # r15 = n rounded down to multiple of 4

	# ===== STEP 1: A += u1*v1^T + u2*v2^T =====
	# For each row i: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	mov $0, %r13               # r13 = row index
.Ls1_row:
	cmp %r14, %r13
	je .Ls1_done

	# Compute base pointer to A[i]
	mov %r13, %rax
	imul %r14, %rax
	shl $3, %rax               # multiply by 8
	add %rsi, %rax             # rax = &A[i][0]

	# Load and broadcast u1[i] and u2[i]
	movsd (%rdx,%r13,8), %xmm2
	vbroadcastsd %xmm2, %ymm2  # ymm2 = u1[i] broadcast
	movsd (%r8,%r13,8), %xmm3
	vbroadcastsd %xmm3, %ymm3  # ymm3 = u2[i] broadcast

	# Vector loop over 4 elements at a time
	mov %r15, %rax
	shr $2, %rax               # rax = n/4
	mov %rax, %rcx             # rcx = vector loop counter
	mov %rax, %rdi             # rdi = temp for A row pointer
.Ls1_vec:
	test %rcx, %rcx
	jle .Ls1_tail
	# A_row_ptr = &A[i][rcx*4]
	# We need to track the current position within the row
	# Let's use rdi as the current A pointer, advancing by 32 each time
	# But we need to recompute each iteration... Let's use a different approach.
	# Actually, let's just use the counter and compute offsets.

	# Let me restructure: use r11 as temp for current A pointer, r12 as temp for current v1/v2 pointer
	# But r11 and r12 are used for x and z. Let's use local stack or different registers.
	# Let's use %rax and %rcx as pointers.

	# Actually, let's just do it simply with offsets from the row base.
	# Row base is in a register. Let me save it.

	# Let me restart this step more carefully.
	# I'll use rax for A row pointer, rcx for v1 pointer, rdx for v2 pointer... but rdx is u1.
	# Let me use r10, r11, r12, r13, r14, r15 which are callee-saved (already saved).
	# But r14=n, r15=n&-4, r13=row, rbx=y, r12=z, r10=w, r11=x.
	# I need 3-4 temporary pointers. Let me use rax, rcx, and stack.

	# Simpler approach: just iterate with a counter and compute addresses.
	mov %r13, %rax
	imul %r14, %rax
	shl $3, %rax
	add %rsi, %rax             # rax = &A[i][0]
	mov %rax, %rcx             # rcx = A row pointer

	# Vector loop
	mov %r15, %rax
	shr $2, %rax               # number of vector iterations
	mov %rax, %r15             # save as counter in r15 (temporarily)
.Ls1_vec_loop:
	test %r15, %r15
	jle .Ls1_tail
	vmovupd (%rcx), %ymm4      # load 4 doubles from A[i][j..j+3]
	vmovupd (%rcx), %ymm5      # we need v1[j..j+3] and v2[j..j+3]
	# Need pointers to v1 and v2 at the current column
	# Current column = (offset of rcx from A base) / 8
	# This is getting complicated. Let me use separate pointers.

	# Let me use a completely different structure:
	# Keep pointers to A row, v1, v2 and advance them together.

	# Actually, the cleanest way:
	# At the start of each row, set:
	#   a_ptr = &A[i][0]
	#   v1_ptr = &v1[0]
	#   v2_ptr = &v2[0]
	# Then in the vector loop, advance all by 32 bytes.

	# Let me redo step 1 properly:
	# I already have rax = &A[i][0]. Let me store pointers in stack or use registers.
	# I'll use r10, r11 temporarily (save w and x first? No, I need them later).
	# Let me just use rax for A, and compute v1/v2 addresses from r14 (n) and the column index.

	# Simpler: since v1 and v2 are full vectors of length n, and we're processing row i,
	# the column index j starts at 0 and goes to n-1.
	# v1[j] is at v1 + j*8, v2[j] is at v2 + j*8.
	# A[i][j] is at A + (i*n + j)*8.

	# Let me use a counter for j (0 to n-1, step 4 for vector, step 1 for scalar).
	mov $0, %rax               # rax = j = 0
	mov %r15, %rcx             # rcx = n_vector = n & -4
	mov %r13, %rdi             # rdi = i (row index)
.Ls1_inner:
	# Vector part: j < n_vector
	cmp %rcx, %rax
	jge .Ls1_scalar_start

	# Compute addresses
	lea (%rdi,%rdi,0), %rdx    # just to use rdx... let me compute properly
	mov %rdi, %rdx
	imul %r14, %rdx
	shl $3, %rdx
	add %rax, %rdx              # rdx = i*n + j
	shl $3, %rdx
	add %rsi, %rdx             # rdx = &A[i][j]

	vmovupd (%rdx), %ymm4
	vmovupd (%rcx,%rax,8), %ymm5   # NO, rcx is n_vector, not v1 pointer!

	# I made an error. Let me use the actual v1 and v2 pointers.
	# v1 is in the original rcx register, but I've been using rcx for other things.
	# Let me reload v1 and v2 pointers from stack.
	# v1 is at 144(%rsp), v2 is at 160(%rsp)

	vmovupd 144(%rsp), %ymm5   # This loads the pointer value, not the data!

	# I need to load the pointer values. Let me do it properly:
	mov 144(%rsp), %r8         # r8 = v1 pointer (but r8 was u2, now we can reuse it? No, r8 is callee-saved? No, r8 is caller-saved!)
	# Actually, in System V: rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.
	# rbx, rbp, r12-r15 are callee-saved.
	# So I can freely use r8, r9, r10, r11, rdi, rsi, rdx, rcx, rax.
	# I've saved r12, r13, r14, r15, rbx. So r10, r11 are free to use (they're caller-saved).

	# Let me restart the whole implementation with cleaner register usage.
	jmp .Ls1_fix

.Ls1_fix:
	# This is getting too messy. Let me write a clean version from scratch.
	hlt

.Ls1_scalar_start:
.Ls1_tail:
.Ls1_done:
.Ls2_done:
.Ls3_done:
.Ls4_done:
	add $80, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	vzeroupper
	ret
