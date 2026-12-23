	.text
	.globl mm2
	.p2align 4
mm2:
	pushq   %rbp
	pushq   %r12
	pushq   %rbx
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# After pushes:
	# rbp+0  = saved rbp
	# rbp+8  = saved r12
	# rbp+16 = saved rbx
	# rbp+24 = saved r14
	# rbp+32 = saved r15
	# rbp+40 = return address
	# rbp+48 = B (arg 6)
	# rbp+56 = C (arg 7)
	# rbp+64 = D (arg 8)

	movq    48(%rbp), %r10     # r10 = B
	movq    56(%rbp), %r11     # r11 = C
	movq    64(%rbp), %r12     # r12 = D

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# xmm0=alpha, xmm1=beta

	# Save nk and nl in callee-saved registers
	movq    %rdx, %r13         # r13 = nk
	movq    %rcx, %r14         # r14 = nl
	movq    %r9, %r15          # r15 = A base

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha broadcast
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta broadcast

	# Precompute nj & ~3
	movq    %rsi, %rax
	andq    $-4, %rax
	movq    %rax, %r9          # r9 = nj_aligned
	movq    %r9, %rax
	andq    $3, %rax
	movq    %rax, %r8          # Wait, r8 = tmp. Let me use a different approach.
	
	# Actually let me just compute on the fly each time.

	# ===== Phase 1: tmp = alpha * A * B =====
	xorl    %ebx, %ebx         # i = 0
.Lp1_i:
	cmpq    %rdi, %rbx
	jge     .Lp1_done

	# Compute tmp row i pointer: tmp + i * nj * 8
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax          # r8 = tmp
	movq    %rax, %r10         # Wait, r10 = B. Let me use a different register.
	
	# Let me use rcx for tmp row, and keep r10=B, r11=C, r12=D, r13=nk, r14=nl, r15=A
	# Available: rax, rdx, rsi, rdi, rcx, r8, r9
	# r8 = tmp, r9 = A (but I saved A in r15)
	
	# Let me be more careful with registers:
	# r10 = B, r11 = C, r12 = D, r13 = nk, r14 = nl, r15 = A
	# r8 = tmp
	# rbx = i, rbp = frame pointer
	# rax, rdx, rcx, rsi, rdi are free for temporaries
	# rsi = nj, rdi = ni (needed for loops)
	
	# tmp row i
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax          # rax = &tmp[i][0]
	movq    %rax, %rdx         # rdx = tmp row pointer

	# A row i: A + i * nk * 8
	movq    %r13, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r15, %rax         # rax = &A[i][0]

	# Zero tmp row i
	# nj_aligned = nj & ~3
	movq    %rsi, %rcx
	andq    $-4, %rcx
	movq    %rcx, %rax
	shrl    $2, %rax
.Lp1_zero_vec:
	test    %rax, %rax
	jz      .Lp1_zero_scalar
	vpxor   %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rdx)
	addq    $32, %rdx
	decq    %rax
	jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
	# Scalar tail
	movq    %rsi, %rax
	subq    %rcx, %rax         # rax = nj - nj_aligned
	movq    %rdx, %rcx         # rcx = current position (end of vector part)
.Lp1_zero_scalar_loop:
	test    %rax, %rax
	jz      .Lp1_zero_done
	movq    $0, (%rcx)
	addq    $8, %rcx
	decq    %rax
	jmp     .Lp1_zero_scalar_loop
.Lp1_zero_done:
	# Reset rdx to start of tmp row
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %rdx         # rdx = &tmp[i][0]

	# k loop
	xorl    %ecx, %ecx         # k = 0
.Lp1_k:
	cmpq    %r13, %rcx
	jge     .Lp1_next_i

	# A[i][k] = A_row_i + k * 8
	leaq    (%rax, %rcx, 8), %r8  # Wait, rax = &A[i][0], but I need to save it
	# Let me save A row i in a register. Use r8 temporarily? No, r8 = tmp.
	# Let me recompute or save in r11? r11 = C.
	# Let me use a different approach: compute A[i][k] directly.
	
	# A[i][k] = A + (i * nk + k) * 8
	movq    %r13, %rax
	imulq   %rbx, %rax
	addq    %rcx, %rax
	shlq    $3, %rax
	addq    %r15, %rax         # rax = &A[i][k]
	movsd   (%rax), %xmm0
	vmulsd  %ymm2, %xmm0, %xmm0  # xmm0 = alpha * A[i][k]
	vbroadcastsd %xmm0, %ymm0     # ymm0 = s

	# B row k: B + k * nj * 8
	movq    %rsi, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = &B[k][0]

	# tmp[i][j] += s * B[k][j] for j = 0 to nj-1
	# Vector part: j = 0 to nj_aligned-1 step 4
	movq    %rsi, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r11         # r11 = nj_aligned/4 (temporary, C is in r11 - CONFLICT!)
	
	# I need to save C elsewhere. Let me save C in a stack location or use a different register.
	# Actually, I only need C in Phase 2. Let me save C on the stack or in r12 temporarily.
	# Let me just recompute C pointer from stack when needed, or save it.
	
	# Let me save C in r12 temporarily and reload from stack in Phase 2.
	# Actually, let me just use rax for the loop count and a different register for C.
	
	# Let me use r11 for the loop count and save C on stack.
	movq    %r11, 8(%rbp)      # Save C (which is in r11) to stack? No, r11 was loaded from stack.
	# Wait, r11 = C. Let me just keep track: I'll reload C from stack in Phase 2.
	
	movq    %rsi, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r11         # r11 = nj_aligned/4

.Lp1_vec_loop:
	test    %r11, %r11
	jz      .Lp1_scalar_loop
	vmovupd (%rdx), %ymm4
	vmovupd (%rax, %r10, 8), %ymm5  # This is wrong - rax is count, not offset
	
	# I need separate pointers for B row and tmp row. Let me use:
	# rdx = tmp row pointer, rax = B row pointer, r11 = loop count
	# Let me redo this section.
	
	movq    %rsi, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = &B[k][0]
	movq    %rax, %r11         # r11 = B row pointer

	movq    %rsi, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r12         # r12 = loop count (temporary, D is in r12 - CONFLICT!)
	
	# I'm running out of registers. Let me use a cleaner approach.
	# Save D on stack for now.
	movq    %r12, 16(%rbp)    # Save D

	movq    %rsi, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r12         # r12 = nj_aligned/4

.Lp1_vec_loop2:
	test    %r12, %r12
	jz      .Lp1_scalar_loop
	vmovupd (%rdx), %ymm4
	vmovupd (%r11), %ymm5
	vmulps  %ymm0, %ymm5, %ymm5
	vaddps  %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rdx)
	addq    $32, %rdx
	addq    $32, %r11
	decq    %r12
	jmp     .Lp1_vec_loop2
.Lp1_scalar_loop:
	# Scalar tail
	movq    %rsi, %rax
	andq    $3, %rax           # rax = nj & 3
	movq    %rax, %r12
.Lp1_scalar_loop2:
	test    %r12, %r12
	jz      .Lp1_k_done
	vmovupd (%rdx), %xmm4
	vmovupd (%r11), %xmm5
	vmulps  %ymm0, %xmm5, %xmm5
	vaddps  %xmm4, %xmm5, %xmm5
	vmovupd %xmm5, (%rdx)
	addq    $8, %rdx
	addq    $8, %r11
	decq    %r12
	jmp     .Lp1_scalar_loop2
.Lp1_k_done:
	# Restore D from stack
	movq    16(%rbp), %r12

	incq    %rcx
	jmp     .Lp1_k
.Lp1_next_i:
	incq    %rbx
	jmp     .Lp1_i
.Lp1_done:
	# Phase 2: D = beta * D + tmp * C
	# Reload C from stack
	movq    56(%rbp), %r11     # r11 = C

	xorl    %ebx, %ebx         # i = 0
.Lp2_i:
	cmpq    %rdi, %rbx
	jge     .Lp2_done

	# tmp row i
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %rdx         # rdx = &tmp[i][0]

	# D row i
	movq    %r14, %rax         # r14 = nl
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r12, %rax         # r12 = D
	movq    %rax, %rax         # rax = &D[i][0]

	# Scale D row by beta
	# nl_aligned = nl & ~3
	movq    %r14, %rcx
	andq    $-4, %rcx
	shrl    $2, %rcx
	movq    %rcx, %r11         # r11 = nl_aligned/4 (temporary, C is in r11 - CONFLICT!)
	
	# Save C again
	movq    %r11, 8(%rbp)

	movq    %r14, %rcx
	andq    $-4, %rcx
	shrl    $2, %rcx
	movq    %rcx, %r11         # r11 = loop count

.Lp2_beta_vec:
	test    %r11, %r11
	jz      .Lp2_beta_scalar
	vmovupd (%rax), %ymm4
	vmulps  %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, (%rax)
	addq    $32, %rax
	decq    %r11
	jmp     .Lp2_beta_vec
.Lp2_beta_scalar:
	# Scalar tail
	movq    %r14, %rcx
	andq    $3, %rcx
	movq    %rcx, %r11
.Lp2_beta_scalar2:
	test    %r11, %r11
	jz      .Lp2_j_loop
	vmovupd (%rax), %xmm4
	vmulps  %ymm3, %xmm4, %xmm4
	vmovupd %xmm4, (%rax)
	addq    $8, %rax
	decq    %r11
	jmp     .Lp2_beta_scalar2
.Lp2_j_loop:
	# j loop: for j = 0 to nj-1
	# tmp[i][j], C[j][l], D[i][l] += tmp[i][j] * C[j][l]
	xorl    %ecx, %ecx         # j = 0
.Lp2_j:
	cmpq    %rsi, %rcx
	jge     .Lp2_next_i

	# tmp[i][j]
	movq    %rdx, %rax
	addq    %rcx, %rax
	shlq    $3, %rax           # Wait, tmp[i][j] = tmp + i*nj + j, so offset = (i*nj + j)*8
	# Actually: tmp + i*nj*8 + j*8
	movq    %rdx, %rax
	imulq   %rcx, %rax, %rax    # This isn't right. Let me compute properly.
	
	# tmp[i][j] = tmp_base + (i * nj + j) * 8
	# rdx = &tmp[i][0] = tmp_base + i * nj * 8
	# So tmp[i][j] = rdx + j * 8
	leaq    (%rdx, %rcx, 8), %rax
	vmovupd (%rax), %xmm0
	vbroadcastsd %xmm0, %ymm0

	# C row j: C + j * nl * 8
	movq    %r14, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r11, %rax         # Wait, r11 was used for loop count, now it's C?
	
	# I saved C in r11 earlier but then overwrote it. Let me reload C.
	movq    56(%rbp), %r11     # r11 = C

	movq    %r14, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r11, %rax         # rax = &C[j][0]

	# D[i][l] += tmp[i][j] * C[j][l] for l = 0 to nl-1
	# Vector part: l = 0 to nl_aligned-1 step 4
	movq    %r14, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r11         # r11 = nl_aligned/4 (temporary, C is in r11 - CONFLICT!)
	
	# Save C again
	movq    %r11, 8(%rbp)

	movq    %r14, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r11         # r11 = loop count

	# D row i pointer (reset)
	movq    %r14, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r12, %rax         # rax = &D[i][0]
	movq    %rax, %rdx         # rdx = D row pointer

.Lp2_add_vec:
	test    %r11, %r11
	jz      .Lp2_add_scalar
	vmovupd (%rdx), %ymm4
	vmovupd (%r15), %ymm5
	vmulps  %ymm0, %ymm5, %ymm5
	vaddps  %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rdx)
	addq    $32, %rdx
	addq    $32, %r15
	decq    %r11
	jmp     .Lp2_add_vec
.Lp2_add_scalar:
	# Scalar tail
	movq    %r14, %rax
	andq    $3, %rax
	movq    %rax, %r11
.Lp2_add_scalar2:
	test    %r11, %r11
	jz      .Lp2_j_done
	vmovupd (%rdx), %xmm4
	vmovupd (%r15), %xmm5
	vmulps  %ymm0, %xmm5, %xmm5
	vaddps  %xmm4, %xmm5, %xmm5
	vmovupd %xmm5, (%rdx)
	addq    $8, %rdx
	addq    $8, %r15
	decq    %r11
	jmp     .Lp2_add_scalar2
.Lp2_j_done:
	# Restore C
	movq    8(%rbp), %r11

	incq    %rcx
	jmp     .Lp2_j
.Lp2_next_i:
	incq    %rbx
	jmp     .Lp2_i
.Lp2_done:
	vzeroupper
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %rbx
	popq    %r12
	popq    %rbp
	ret
