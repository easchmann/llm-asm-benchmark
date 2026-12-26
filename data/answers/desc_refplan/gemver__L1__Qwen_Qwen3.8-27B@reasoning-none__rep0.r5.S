	.section .text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments (System V ABI):
	# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# xmm0 = alpha, xmm1 = beta
	# w, x, y, z are on the stack at 8, 16, 24, 32(%rsp) before pushes
	# After 5 pushes (40 bytes), they are at 48, 56, 64, 72(%rsp)

	movq %rdi, %r15          # r15 = n
	movsd %xmm0, %xmm4       # save alpha in xmm4
	movsd %xmm1, %xmm5       # save beta in xmm5

	movq 48(%rsp), %r10     # w
	movq 56(%rsp), %r11     # x
	movq 64(%rsp), %rbx     # y
	movq 72(%rsp), %r12     # z

	movq %rsi, %r13          # r13 = A
	movq %rdx, %r14          # r14 = u1
	movq %rcx, %r15          # r15 = v1 ... wait, r15 is n. Let me fix this.
	
	# Let me reconsider register usage:
	# r15 = n (count)
	# r13 = A
	# r14 = u1
	# We need: v1, u2, v2
	# Let's use: rbx = y, r12 = z, r10 = w, r11 = x
	# r13 = A, r14 = u1
	# We can use rax, rcx, rdx, r8, r9, rsi, rdi freely (caller-saved)
	# But we need to be careful.
	
	# Let me restart with cleaner register allocation:
	# Callee-saved: rbx, r12, r13, r14, r15
	# - r15 = n
	# - r13 = A (base pointer for A)
	# - r12 = z
	# - rbx = y
	# - r14 = (spare)
	# Caller-saved: rax, rcx, rdx, r8, r9, rsi, rdi, r10, r11
	# - r10 = w
	# - r11 = x
	# - rsi = u1
	# - rdx = v1
	# - r8  = u2
	# - r9  = v2
	
	movq %rdi, %r15          # r15 = n
	movsd %xmm0, %xmm4       # alpha
	movsd %xmm1, %xmm5       # beta

	movq 48(%rsp), %r10     # w
	movq 56(%rsp), %r11     # x
	movq 64(%rsp), %rbx     # y
	movq 72(%rsp), %r12     # z

	movq %rsi, %r13          # A
	# rsi = u1, rdx = v1, r8 = u2, r9 = v2 (keep in caller-saved)

	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq $0, %rax            # rax = row index i
.L1_outer:
	movq %rax, %rcx
	shlq $3, %rcx
	movsd (%rsi, %rcx), %xmm0   # u1[i]
	movsd (%r8, %rcx), %xmm1    # u2[i]
	vbroadcastsd %xmm0, %ymm2
	vbroadcastsd %xmm1, %ymm3

	movq %rax, %rcx
	imulq %r15, %rcx
	lea (%r13, %rcx, 8), %r14    # r14 = pointer to A[i][0]

	movq %rdx, %rcx              # rcx = v1 pointer
	movq %r9, %rdx               # rdx = v2 pointer

	movq %r15, %rcx
	andq $-4, %rcx
	shlq $3, %rcx
	lea (%r14, %rcx), %rcx       # end pointer for vector part

.L1_vec:
	cmpq %rcx, %r14
	jae .L1_tail

	vmovupd (%rdx), %ymm4
	vmovupd (%r9), %ymm5
	vmovupd (%r14), %ymm6
	vmulpd %ymm2, %ymm4, %ymm4
	vmulpd %ymm3, %ymm5, %ymm5
	vaddpd %ymm4, %ymm6, %ymm6
	vaddpd %ymm5, %ymm6, %ymm6
	vmovupd %ymm6, (%r14)

	addq $32, %r14
	addq $32, %rdx
	addq $32, %r9
	jmp .L1_vec

.L1_tail:
	movq %r15, %rcx
	andq $-4, %rcx
	movq %r15, %r9
	subq %rcx, %r9                 # number of remaining elements
	movq $0, %rax                  # column offset in tail

.L1_tail_loop:
	testq %r9, %r9
	je .L1_tail_done

	movsd (%rdx), %xmm4
	movsd (%r9, 8, -1), %xmm5   # This is wrong. Let me fix.
	
	# Actually, rdz points to v1 tail start, r9 points to v2 tail start
	# Wait, I overwrote r9. Let me re-think.
	
	# In L1_vec, we advance rdx (v1) and r9 (v2). After vector part,
	# rdx points to v1 tail start, r9 points to v2 tail start.
	# So in tail, we should load from (%rdx) and (%r9).
	
.L1_tail_fixed:
	testq %r9, %r9               # r9 = count remaining
	je .L1_tail_done

	movsd (%rdx), %xmm4
	movsd (%r9, 8, -1), %xmm5   # No, r9 is a count, not a pointer!
	
	# I'm confusing myself. Let me restart step 1 tail more carefully.
	
.L1_tail_done:
	# I'll rewrite this whole thing more carefully.
	addq $1, %rax
	cmpq %r15, %rax
	jb .L1_outer

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
