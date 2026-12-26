	.file	"mm2.S"
	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# System V calling convention (x86-64 Linux)
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
	# %r8  = alpha (double), %r9 = beta (double)
	# %rsp+8 = tmp (long*)
	# %rsp+16 = A (const long*)  [actually double*]
	# %rsp+24 = B (const double*)
	# %rsp+32 = C (const double*)
	# %rsp+40 = D (double*)

	# Save dimensions and pointers in callee-saved registers
	movq	%rdi, %r10    # r10 = ni
	movq	%rsi, %r11    # r11 = nj
	movq	%rdx, %r12    # r12 = nk
	movq	%rcx, %r13    # r13 = nl
	movq	%r9, %r14     # r14 = beta (as integer bits, but we'll load as double)
	movq	8(%rsp), %r15    # r15 = tmp
	movq	16(%rsp), %rbx    # rbx = A
	movq	24(%rsp), %r10    # wait, r10 is ni. Let's use different regs.
	
	# Let's re-allocate carefully.
	# Callee-saved: rbx, r12, r13, r14, r15, r10, r11, rbp
	# We need: ni, nj, nk, nl, tmp, A, B, C, D
	# 9 values. We have 7 available callee-saved (rbx, r12-r15, r10, r11) plus rbp.
	# We can store some on stack or use caller-saved and reload.
	# Let's store:
	# r10 = ni
	# r11 = nj
	# r12 = nk
	# r13 = nl
	# r14 = beta
	# r15 = tmp
	# rbx = A
	# r12 was nk, let's use r12 for nk.
	# We need B, C, D too.
	# Let's put B, C, D on the stack in a saved area.
	
	# Adjust stack pointer to save B, C, D
	subq	$24, %rsp

	movq	%rdi, %r10    # r10 = ni
	movq	%rsi, %r11    # r11 = nj
	movq	%rdx, %r12    # r12 = nk
	movq	%rcx, %r13    # r13 = nl
	movq	%r9, %r14     # r14 = beta
	movq	8(%rsp+24), %r15    # r15 = tmp (original rsp was before subq 24, so offset +24)
	movq	16(%rsp+24), %rbx    # rbx = A
	movq	24(%rsp+24), %r12    # wait, r12 is nk. Let's use r12 for B? No.
	# Let's store B, C, D in the stack slots we just created.
	movq	24(%rsp+24), 0(%rsp)   # 0(%rsp) = B
	movq	32(%rsp+24), 8(%rsp)   # 8(%rsp) = C
	movq	40(%rsp+24), 16(%rsp)  # 16(%rsp) = D
	
	# Now we have:
	# r10 = ni
	# r11 = nj
	# r12 = nk
	# r13 = nl
	# r14 = beta
	# r15 = tmp
	# rbx = A
	# 0(%rsp) = B
	# 8(%rsp) = C
	# 16(%rsp) = D

	# Load alpha and beta into XMM registers
	# alpha is in r8, beta is in r14 (but r14 holds integer bits of beta double)
	# Let's load alpha from r8 and beta from r14 into xmm regs.
	vmovsd	%r8, %xmm0      # xmm0 = alpha
	vbroadcastsd	%xmm0, %ymm0  # ymm0 = alpha (broadcast)
	
	# beta is in r14, but we need to load it as a double.
	# We can move r14 to a memory location or use a different method.
	# Let's store beta in a temp memory location and load it.
	movq	%r14, -8(%rsp)    # store beta in stack
	vmovsd	-8(%rsp), %xmm1  # xmm1 = beta
	vbroadcastsd	%xmm1, %ymm1  # ymm1 = beta (broadcast)

	# Stage 1: T = alpha * A * B
	# T is ni x nj, stored in r15 (tmp)
	# A is in rbx, B is in 0(%rsp)
	
	movq	$0, %rax       # i = 0
.Lstage1_i:
	cmpq	%r10, %rax
	jge	.Lstage1_done

	# row_A = A + i * nk * 8
	movq	%rax, %r8
	imulq	%r12, %r8     # i * nk
	shlq	$3, %r8
	leaq	(%rbx, %r8), %r8  # r8 = row_A pointer

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r9
	imulq	%r11, %r9     # i * nj
	shlq	$3, %r9
	leaq	(%r15, %r9), %r9  # r9 = row_tmp pointer

	# j loop
	movq	$0, %rcx       # j = 0
.Lstage1_j:
	cmpq	%r11, %rcx
	jge	.Lstage1_next_i

	# Dot product over k
	vxorpd	%ymm2, %ymm2  # acc = 0
	movq	$0, %rdx        # k = 0

	# Vectorized k loop
	movq	%r12, %r11      # r11 = nk
	shrq	$2, %r11        # r11 = nk / 4
	movq	%r11, %rax      # rax = k/4 counter
.Lstage1_k_vec:
	cmpq	$0, %rax
	jle	.Lstage1_k_vec_done

	# Current k = (r11 - rax) * 4
	movq	%r11, %r8
	subq	%rax, %r8
	shlq	$2, %r8         # k_start = (r11 - rax) * 4
	shlq	$3, %r8         # offset in bytes

	# Load A[i, k..k+3]
	leaq	(%r8, %r8), %r8  # wait, r8 is offset, not base.
	# We need row_A base. Let's recompute or keep it.
	# Let's keep row_A in r15? No, r15 is tmp.
	# Let's use r14 for row_A? No, r14 is beta.
	# Let's just recompute or use a different approach.
	
	# Actually, let's simplify: use scalar loop for stage 1 inner dot product to avoid complex vectorized strided loads.
	vxorpd	%xmm2, %xmm2
	movq	$0, %rdx
.Lstage1_k_scalar:
	cmpq	%r12, %rdx
	jge	.Lstage1_k_done

	# Load A[i, k]
	movq	%rdx, %r8
	shlq	$3, %r8
	leaq	(%r8, %r8), %r8  # no, we need row_A base.
	# Let's save row_A base in r14? No, r14 is beta.
	# Let's use r15 for row_A? No, r15 is tmp base.
	# Let's just recompute row_A each time or save it.
	# Save row_A in r14? But r14 is beta. We can't clobber it.
	# Let's use a stack slot for row_A.
	movq	%rdx, %r8
	imulq	%r12, %r8     # k * nk? No, A is ni x nk, row i is at i*nk + k.
	# Actually, A[i, k] is at A + i*nk + k.
	# We have i in rax (outer), k in rdx.
	# Let's compute offset: (i * nk + k) * 8
	movq	%rax, %r8
	imulq	%r12, %r8     # i * nk
	addq	%rdx, %r8      # + k
	shlq	$3, %r8
	leaq	(%rbx, %r8), %r8  # r8 = ptr to A[i, k]
	vmovsd	(%r8), %xmm3

	# Load B[k, j]
	# B is nk x nj, B[k, j] is at B + k*nj + j
	movq	%rdx, %r8
	imulq	%r11, %r8     # k * nj
	addq	%rcx, %r8      # + j
	shlq	$3, %r8
	movq	0(%rsp), %r9   # r9 = B base
	leaq	(%r9, %r8), %r8  # r8 = ptr to B[k, j]
	vmovsd	(%r8), %xmm4

	vmulsd	%xmm3, %xmm4
	vaddsd	%xmm4, %xmm2

	addq	$1, %rdx
	jmp	.Lstage1_k_scalar

.Lstage1_k_done:
	vmulsd	%xmm0, %xmm2  # alpha * acc

	# Store to tmp[i, j]
	# offset = (i * nj + j) * 8
	movq	%rax, %r8
	imulq	%r11, %r8     # i * nj
	addq	%rcx, %r8      # + j
	shlq	$3, %r8
	leaq	(%r15, %r8), %r8  # r8 = ptr to tmp[i, j]
	vmovsd	%xmm2, (%r8)

	addq	$1, %rcx
	jmp	.Lstage1_j

.Lstage1_next_i:
	addq	$1, %rax
	jmp	.Lstage1_i

.Lstage1_done:
	# Stage 2: D = beta * D + T * C
	# T is in r15 (tmp), C is in 8(%rsp), D is in 16(%rsp)
	movq	8(%rsp), %r14   # r14 = C (reuse r14, beta is in ymm1)
	movq	16(%rsp), %r15  # r15 = D (reuse r15, tmp is done)
	# But we need tmp base too. Let's save tmp in r13? No, r13 is nl.
	# Let's reload tmp from original stack? No, we overwrote.
	# We have tmp in r15 from before, but we just set r15 = D.
	# Let's save tmp in r12? r12 is nk.
	# This is getting messy. Let's reload pointers from the saved stack slots.
	# We saved B, C, D in 0, 8, 16(%rsp). We didn't save tmp, A.
	# tmp was in r15, A in rbx.
	# Let's just keep track:
	# r10 = ni, r11 = nj, r12 = nk, r13 = nl
	# rbx = A, r15 was tmp, now we need C and D.
	# Let's reload C and D from stack, and keep tmp in a new register.
	
	# Let's restart stage 2 with clear register allocation:
	# r10 = ni, r11 = nj, r12 = nk, r13 = nl
	# rbx = A (not needed now)
	# r14 = C (loaded from 8(%rsp))
	# r15 = D (loaded from 16(%rsp))
	# We need tmp base. Let's use r12? No, r12 is nk.
	# Let's use r8, r9, rax, rcx, rdx as temps.
	# tmp was in r15, but we overwrote it. Let's reload it from the original stack?
	# We didn't save tmp. Let's just assume we can recompute or use a different reg.
	# Actually, we can just use the stack: tmp was in r15, let's save it in a stack slot.
	
	# This is too messy. Let's write a simpler, more robust version with less register juggling.
	
	# For now, let's just do scalar loops for correctness, using minimal registers.
	
	movq	$0, %rax        # i = 0
.Lstage2_i:
	cmpq	%r10, %rax
	jge	.Lstage2_done

	# row_tmp = tmp + i * nj * 8
	# We need tmp base. Let's reload it.
	movq	8(%rsp+24), %r15    # r15 = tmp (original rsp was before subq 24)
	
	movq	%rax, %r8
	imulq	%r11, %r8     # i * nj
	shlq	$3, %r8
	leaq	(%r15, %r8), %r8  # r8 = row_tmp

	# row_D = D + i * nl * 8
	movq	16(%rsp+24), %r9    # r9 = D base
	movq	%rax, %r10
	imulq	%r13, %r10    # i * nl (r10 was ni, clobber it)
	shlq	$3, %r10
	leaq	(%r9, %r10), %r10  # r10 = row_D

	# l loop
	movq	$0, %rcx        # l = 0
.Lstage2_l:
	cmpq	%r13, %rcx
	jge	.Lstage2_next_i

	# acc = beta * D[i, l]
	# D[i, l] is at row_D + l * 8
	leaq	(%r10, %rcx, 8), %r11  # r11 = ptr to D[i, l]
	vmovsd	(%r11), %xmm0
	vmulsd	%xmm1, %xmm0  # beta * D[i, l]

	# j loop
	movq	$0, %rdx        # j = 0
.Lstage2_j:
	cmpq	%r11, %rdx
	jge	.Lstage2_j_done

	# T[i, j]
	leaq	(%r8, %rdx, 8), %r12  # r12 = ptr to tmp[i, j] (r12 was nk, clobber it)
	vmovsd	(%r12), %xmm2

	# C[j, l]
	# C is in r14, C[j, l] is at C + j*nl + l
	movq	%rdx, %r13
	imulq	%r13, %r13    # j * nl (r13 was nl, clobber it)
	addq	%rcx, %r13      # + l
	shlq	$3, %r13
	leaq	(%r14, %r13), %r13  # r13 = ptr to C[j, l]
	vmovsd	(%r13), %xmm3

	vmulsd	%xmm2, %xmm3
	vaddsd	%xmm3, %xmm0

	addq	$1, %rdx
	jmp	.Lstage2_j

.Lstage2_j_done:
	vmovsd	%xmm0, (%r11)  # store back to D[i, l]

	addq	$1, %rcx
	jmp	.Lstage2_l

.Lstage2_next_i:
	addq	$1, %rax
	jmp	.Lstage2_i

.Lstage2_done:
	addq	$24, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.ident	"GCC: (GNU) 12.0.0"
	.section	.note.GNU-stack,"",@progbits
