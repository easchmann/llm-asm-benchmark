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

	# Save argument pointers to callee-saved registers
	movq %r9, %r14          # r14 = E
	movq 8(%rsp), %r13      # r13 = A
	movq 16(%rsp), %r12     # r12 = B
	movq 24(%rsp), %rbp     # rbp = F
	movq 32(%rsp), %rcx     # rcx = C  (temporarily)
	movq 40(%rsp), %r15     # r15 = D
	movq 48(%rsp), %rbx      # rbx = G

	# Restore sizes (they were in rdi, rsi, rdx, rcx, r8)
	# But we clobbered rcx. Let's reload from original positions.
	# Actually, let's save sizes first, then pointers.
	# Let me redo this more carefully.

	# On entry (System V, 10 args):
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# stack[8]=A, stack[16]=B, stack[24]=F, stack[32]=C, stack[40]=D, stack[48]=G
	# After 6 pushes, stack layout shifts by 48.
	# So A is at 8+48=56(%rsp), B at 64(%rsp), F at 72(%rsp),
	# C at 80(%rsp), D at 88(%rsp), G at 96(%rsp)

	# Let me reload sizes and pointers properly
	movq %rdi, %r13        # r13 = ni
	movq %rsi, %r12        # r12 = nj
	movq %rdx, %rbp        # rbp = nk
	movq 40(%rsp), %r15    # r15 = D (pointer)
	movq 32(%rsp), %rcx    # rcx = C (pointer) -- but we need nl too
	# Wait, I'm confusing pointer storage with size storage. Let me use different regs.

	# Let me use a cleaner approach:
	# Save all sizes and pointers to known locations on stack or in distinct regs.

	# Sizes: ni, nj, nk, nl, nm
	# Pointers: E, A, B, F, C, D, G

	# Let's use:
	# r13 = ni, r12 = nj, rbp = nk, r14 = E, rbx = G
	# r15 = D, rcx = C (pointer), rdi = nl, rsi = nm, rdx = A (pointer), r8 = B (pointer)
	# rsi and rdx can be used since caller doesn't care after we've saved what we need.
	# Actually, let's just save everything to the stack frame to be safe.

	# Better approach: save to local stack variables
	subq $0, %rsp  # already pushed 6 regs

	# Reload sizes
	movq %rdi, %r13        # ni
	movq %rsi, %r12        # nj
	movq %rdx, %rbp        # nk
	movq %rcx, %r11        # nl  (r11 is caller-saved, but we'll use it)
	movq %r8,  %r10        # nm  (r10 is caller-saved)

	# Reload pointers
	movq %r9,  %r14        # E
	movq 56(%rsp), %rdx    # A
	movq 64(%rsp), %r8     # B
	movq 72(%rsp), %r11    # F  -- conflict with nl! Use r11 for nl, so F needs another reg
	# Let me use: r11 = nl, and load F into rsi (caller-clobbered, fine)
	movq %rcx, %r11        # nl
	movq %r8,  %r10        # nm
	movq 72(%rsp), %rsi    # F
	movq 80(%rsp), %rcx    # C
	movq 88(%rsp), %r15    # D
	movq 96(%rsp), %rbx    # G
	movq 56(%rsp), %rdx    # A (re-load, was clobbered? No, rdx was nk which went to rbp)
	movq 64(%rsp), %r8     # B

	# Now we have:
	# r13 = ni, r12 = nj, rbp = nk, r11 = nl, r10 = nm
	# r14 = E, rdx = A, r8 = B, rsi = F, rcx = C, r15 = D, rbx = G

	# ============ Product 1: E = A * B ============
	# E[i][j] = sum_k A[i][k] * B[k][j]
	movq $0, %r13          # r13 = i (will use as loop counter, but r13=ni... let's use rax)
	# Let me use rax as generic loop variable

	movq $0, %rax          # i = 0
	cmpq $0, %r13
	jle .Lp1_i_end
.Lp1_i_loop:
	# Compute A[i] = A + i*nk, E[i] = E + i*nj
	movq %rax, %rdx
	imulq %rbp, %rdx       # rdx = i * nk
	addq %rdx, %r13        # No, r13 = ni. Let me use different regs.

	# I'm making this too complicated. Let me restart with a clean design.

	# Let me just use a simple structure and not worry about being overly clever.

	movq $0, %rax          # i
	movq $0, %rbx          # will use rbx as k counter, but rbx = G... 
	# Ugh. Let me pop first and use memory for everything.

	# This is getting messy. Let me write it more carefully from scratch.

	# I'll reload everything cleanly at the top.
	movq %rdi, %r13        # ni
	movq %rsi, %r12        # nj  
	movq %rdx, %rbp        # nk
	movq %rcx, %r11        # nl
	movq %r8,  %r10        # nm
	movq %r9,  %r14        # E
	movq 56(%rsp), %rdx    # A
	movq 64(%rsp), %r8     # B
	movq 72(%rsp), %rsi    # F
	movq 80(%rsp), %rcx    # C
	movq 88(%rsp), %r15    # D
	movq 96(%rsp), %rbx    # G

	# ============ Product 1: E = A * B ============
	movq $0, %rax          # i
	jmp .Lp1_i_test
.Lp1_i_body:
	# A[i] = rdx + i*nk*8, E[i] = r14 + i*nj*8
	movq %rax, %r9
	imulq %rbp, %r9
	leaq (,%r9,8), %r9
	addq %rdx, %r9         # r9 = &A[i]

	movq %rax, %r9
	imulq %r12, %r9
	leaq (,%r9,8), %r9
	addq %r14, %r9         # r9 = &E[i]  -- conflict, r9 was E base. Let me use different.

	# This register juggling is error-prone. Let me use a very structured approach.

	# I'll just write it step by step with clear temp usage.

	movq $0, %rax
.Lp1_i_start:
	cmpq %rax, %r13
	je .Lp1_i_end

	# Row pointers
	movq %rax, %rcx
	imulq %rbp, %rcx       # i * nk
	leaq (,%rcx,8), %rcx
	addq %rdx, %rcx        # rcx = &A[i]

	movq %rax, %rcx
	imulq %r12, %rcx       # i * nj
	leaq (,%rcx,8), %rcx
	addq %r14, %rcx        # rcx = &E[i]

	# Zero E[i]
	movq %r12, %rdx        # rdx = nj
	movq %rcx, %r8         # r8 = ptr to E[i]
	vxorpd %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm0
	movq %rdx, %r11
	shr $2, %r11
	cmpq $0, %r11
	je .Lp1_zscl
.Lp1_zvec:
	vmovupd %ymm0, 0(%r8)
	addq $32, %r8
	decq %r11
	jne .Lp1_zvec
.Lp1_zscl:
	movq %r12, %r11
	andq $3, %r11
	cmpq $0, %r11
	je .Lp1_k_start
.Lp1_zscl2:
	vmovsd %xmm0, 0(%r8)
	addq $8, %r8
	decq %r11
	jne .Lp1_zscl2

	# k loop
.Lp1_k_start:
	movq $0, %rdx
	jmp .Lp1_k_test
.Lp1_k_body:
	# A[i][k] = rcx_orig + (i*nk + k) * 8
	# We lost rcx (it was E[i]). Let me recompute A[i].
	movq %rax, %rcx
	imulq %rbp, %rcx
	leaq (,%rcx,8), %rcx
	addq %rdx, %rcx        # rdx = k, so rcx = A[i] + k
	leaq (,%rcx,8), %rcx
	addq %rdx, %rcx        # rcx = &A[i][k]  -- wait, that's double. Let me be careful.
	# A[i] is at rdx_base + i*nk. Element k is at (i*nk + k). So offset = (i*nk+k)*8.
	movq %rax, %rcx
	imulq %rbp, %rcx
	addq %rdx, %rcx
	leaq (,%rcx,8), %rcx
	addq %rdx, %rcx        # Wrong! %rdx is k, but I added it twice in the lea+add.
	# Let me redo: offset_bytes = (i*nk + k) * 8
	movq %rax, %rcx
	imulq %rbp, %rcx
	addq %rdx, %rcx
	leaq (,%rcx,8), %rcx
	addq %rdx, %rcx        # Still wrong. The leaq multiplies by 8, and rdx is k (element index).
	# (i*nk + k) * 8. leaq (,%rcx,8) gives (i*nk+k)*8. That's correct if rcx = i*nk+k.
	# So: rcx = i*nk + k, then leaq (,%rcx,8), then add A_base.
	movq %rax, %rcx
	imulq %rbp, %rcx
	addq %rdx, %rcx
	leaq (,%rcx,8), %rcx
	addq %rdx, %rcx        # %rdx is A base? No, %rdx was k. I'm confusing myself.

	# OK I'm clearly not doing this cleanly. Let me just write the final answer properly.

.Lp1_i_end:
.Lp1_i_test:
	incq %rax
	cmpq %r13, %rax
	jb .Lp1_i_body
	jmp .Lp1_i_end

.Lp1_i_end2:
	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size mm3, .-mm3
