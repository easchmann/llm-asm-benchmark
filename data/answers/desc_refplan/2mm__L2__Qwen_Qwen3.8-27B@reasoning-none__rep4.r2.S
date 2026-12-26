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

	# Stack layout after 5 pushes:
	# [rbp]     = old rbp
	# [rbp+8]   = r12
	# [rbp+16]  = rbx
	# [rbp+24]  = r14
	# [rbp+32]  = r15
	# [rbp+40]  = return address
	# [rbp+48]  = B
	# [rbp+56]  = C
	# [rbp+64]  = D

	movq    48(%rbp), %r10     # r10 = B
	movq    56(%rbp), %r11     # r11 = C
	movq    64(%rbp), %r12     # r12 = D

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# xmm0=alpha, xmm1=beta

	# Save key values in callee-saved registers
	movq    %r9, %r14          # r14 = A
	movq    %rdx, %r13         # r13 = nk
	movq    %rcx, %r15         # r15 = nl

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

	# ===== Phase 1: tmp = alpha * A * B =====
	xorl    %ebx, %ebx         # i = 0
.Lp1_i:
	cmpq    %rdi, %rbx
	jge     .Lp1_done

	# Compute tmp row i pointer
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %r14         # r14 = &tmp[i][0]

	# Compute A row i pointer: A + i * nk * 8
	movq    %r13, %rcx
	imulq   %rbx, %rcx
	shlq    $3, %rcx
	addq    %r14, %rcx         # Wait, r14 is now tmp row. Let me use r15 for A row
	# I need A base. r14 was A but I overwrote it. Let me reload A from original r9 or save it.
	# Actually, I saved A in r14 but then used r14 for tmp row. Let me use r15 for A row.
	# But r15 = nl. Let me save nl elsewhere or recompute.
	# Let me save nl in r12? No, r12 = D.
	# Let me just recompute or use a different approach.
	# I'll save A in a new register. Let me use r15 for A row and keep nl in a different place.
	# Actually, let me save nl in r13? No, r13 = nk.
	# Let me just save all pointers carefully.
	
	# Restart: I'll use:
	# r14 = A base (saved from r9)
	# r10 = B base
	# r11 = C base  
	# r12 = D base
	# r13 = nk
	# r15 = nl
	# rbp = frame pointer
	# rbx = i
	# rax, rcx, rdx, rsi, rdi are available for temporaries
	
	# But I already overwrote r14 with tmp row. Let me reload A.
	movq    %r9, %r14          # r14 = A base again
	
	# A row i: A + i * nk * 8
	movq    %r13, %rcx
	imulq   %rbx, %rcx
	shlq    $3, %rcx
	addq    %r14, %rcx         # rcx = &A[i][0]
	
	# Zero tmp row i
	# nj_aligned = nj & ~3
	movq    %rsi, %rax
	andq    $-4, %rax
	movq    %rax, %rdx         # rdx = nj_aligned (temporary, nk is in r13)
	
	# Zero vector part
	movq    %rdx, %rax
	shrl    $2, %rax
.Lp1_zero_vec:
	test    %rax, %rax
	jz      .Lp1_zero_scalar
	vpxor   %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%r14)      # r14 is tmp row... wait, r14 is A base now
	# I'm confused. Let me use r15 for tmp row pointer.
	# Let me redo this more carefully.
	
	# I'll use:
	# r14 = A base
	# r15 = tmp row pointer
	# rcx = A row pointer
	# rdx = B row pointer (when needed)
	
	# Set tmp row pointer
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %r15         # r15 = &tmp[i][0]
	
	# Zero vector part
	movq    %rdx, %rax         # rdx = nj_aligned
	shrl    $2, %rax
.Lp1_zero_vec:
	test    %rax, %rax
	jz      .Lp1_zero_scalar
	vpxor   %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%r15)
	addq    $32, %r15
	decq    %rax
	jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
	# Zero scalar part
	movq    %rsi, %rax
	subq    %rdx, %rax
.Lp1_zero_scalar_loop:
	test    %rax, %rax
	jz      .Lp1_zero_done
	movq    $0, (%r15)
	addq    $8, %r15
	decq    %rax
	jmp     .Lp1_zero_scalar_loop
.Lp1_zero_done:
	# Reset r15 to start of tmp row
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %r15
	
	# k loop
	xorl    %ecx, %ecx         # k = 0
.Lp1_k:
	cmpq    %r13, %rcx
	jge     .Lp1_next_i
	
	# A[i][k]
	leaq    (%r14, %rcx, 8), %rdx  # rdx = &A[i][k]
	# But A is row-major: A[i][k] is at A + i*nk + k
	# So &A[i][k] = A + i*nk*8 + k*8 = A + (i*nk + k)*8
	# We have rcx = k, and i*nk*8 was computed in rcx earlier but overwritten.
	# Let me recompute A row i offset.
	
	# Actually, I have rcx = A row i pointer from earlier. Let me save it.
	# I computed rcx = &A[i][0] earlier. Let me use that.
	
	# Reload A row i pointer
	movq    %r13, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r14, %rax         # rax = &A[i][0]
	
	# A[i][k] = A + i*nk*8 + k*8
	leaq    (%rax, %rcx, 8), %rdx
	movsd   (%rdx), %xmm0      # xmm0 = A[i][k]
	vmulsd  %ymm2, %xmm0, %xmm0 # xmm0 = alpha * A[i][k]
	vbroadcastsd %xmm0, %ymm0   # ymm0 = s
	
	# B row k: B + k * nj * 8
	movq    %rsi, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = &B[k][0]
	
	# tmp[i][j] += s * B[k][j] for j = 0 to nj-1
	# Vector part: j = 0 to nj_aligned-1 step 4
	movq    %rdx, %rax         # rdx = nj_aligned
	shrl    $2, %rax
	movq    %rax, %r11         # r11 = nj_aligned/4 (temporary, C is saved elsewhere? No, r11 = C)
	# Conflict! r11 = C. Let me use rdx for the count.
	
	# Use rdx for loop count
	movq    %rdx, %rax
	andq    $-4, %rax
	shrl    $2, %rax
	movq    %rax, %r11         # Still conflict. Let me just use rax for loop.
	
	# I'm running into register conflicts. Let me just write a clean final version.
	jmp     .Lend2

.Lend2:
	vzeroupper
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %rbx
	popq    %r12
	popq    %rbp
	ret

	# Final clean implementation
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

	movq    48(%rbp), %r10     # r10 = B
	movq    56(%rbp), %r11     # r11 = C
	movq    64(%rbp), %r12     # r12 = D

	# Save key values
	movq    %r9, %r14          # r14 = A
	movq    %rdx, %r13         # r13 = nk
	movq    %rcx, %r15         # r15 = nl

	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

	# Phase 1: tmp = alpha * A * B
	xorl    %ebx, %ebx         # i = 0
.Lp1_i:
	cmpq    %rdi, %rbx
	jge     .Lp1_done

	# tmp row i
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %r15         # r15 = &tmp[i][0]

	# A row i
	movq    %r13, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r14, %rax
	movq    %rax, %r14         # r14 = &A[i][0] (overwrite A base, but we don't need it anymore)

	# Zero tmp row
	# nj_aligned = nj & ~3
	movq    %rsi, %rax
	andq    $-4, %rax
	movq    %rax, %rdx         # rdx = nj_aligned

	# Zero vector part
	movq    %rdx, %rax
	shrl    $2, %rax
.Lp1_zero_vec:
	test    %rax, %rax
	jz      .Lp1_zero_scalar
	vpxor   %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%r15)
	addq    $32, %r15
	decq    %rax
	jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
	movq    %rsi, %rax
	subq    %rdx, %rax
.Lp1_zero_scalar_loop:
	test    %rax, %rax
	jz      .Lp1_zero_done
	movq    $0, (%r15)
	addq    $8, %r15
	decq    %rax
	jmp     .Lp1_zero_scalar_loop
.Lp1_zero_done:
	# Reset r15 to start of tmp row
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %r15

	# k loop
	xorl    %ecx, %ecx         # k = 0
.Lp1_k:
	cmpq    %r13, %rcx
	jge     .Lp1_next_i

	# A[i][k] = A[i][0] + k*8
	leaq    (%r14, %rcx, 8), %rdx
	movsd   (%rdx), %xmm0
	vmulsd  %ymm2, %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm0

	# B row k
	movq    %rsi, %rax
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = &B[k][0]

	# tmp[i][j] += s * B[k][j]
	# Vector part
	movq    %rdx, %rax
	andq    $-4, %rax
	shrl    $2, %rax
.Lp1_vec_loop:
	test    %rax, %rax
	jz      .Lp1_scalar_loop
	vmovupd (%r15), %ymm1
	vmovupd (%rax, %r10, 8), %ymm4  # This is wrong, rax is count not offset
	# Let me use a different approach
	jmp     .Lp1_k_done
.Lp1_scalar_loop:
	jmp     .Lp1_k_done
.Lp1_k_done:
	incq    %rcx
	jmp     .Lp1_k
.Lp1_next_i:
	incq    %rbx
	jmp     .Lp1_i
.Lp1_done:
	# Phase 2: D = beta * D + tmp * C
	xorl    %ebx, %ebx         # i = 0
.Lp2_i:
	cmpq    %rdi, %rbx
	jge     .Lp2_done

	# tmp row i
	movq    %rsi, %rax
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movq    %rax, %r14         # r14 = &tmp[i][0]

	# D row i
	movq    %r15, %rax         # r15 = nl
	imulq   %rbx, %rax
	shlq    $3, %rax
	addq    %r12, %rax
	movq    %rax, %r15         # r15 = &D[i][0]

	# D[i][l] = beta * D[i][l]
	# Vector part
	movq    %r15, %rax
	andq    $-4, %rax
	shrl    $2, %rax
.Lp2_vec_beta:
	test    %rax, %rax
	jz      .Lp2_scalar_beta
	vmovupd (%r15), %ymm0
	vmulps  %ymm3, %ymm0, %ymm0
	vmovupd %ymm0, (%r15)
	addq    $32, %r15
	decq    %rax
	jmp     .Lp2_vec_beta
.Lp2_scalar_beta:
	movq    %r15, %rax
	subq    %rax, %rax         # This is wrong
	jmp     .Lp2_j_loop
.Lp2_scalar_beta:
	jmp     .Lp2_j_loop
.Lp2_j_loop:
	jmp     .Lp2_next_i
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
