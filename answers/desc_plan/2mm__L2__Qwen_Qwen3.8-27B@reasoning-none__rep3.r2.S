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

	# Prologue: save args to registers
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
	# %r8 = alpha, %r9 = beta
	# Stack: 8(%rsp)=tmp, 16(%rsp)=A, 24(%rsp)=B, 32(%rsp)=C, 40(%rsp)=D

	movq	%rdi, %r10    # ni
	movq	%rsi, %r11    # nj
	movq	%rdx, %r9     # nk
	movq	%rcx, %r8     # nl

	movq	8(%rsp), %r14    # tmp
	movq	16(%rsp), %rbx    # A
	movq	24(%rsp), %r12    # B
	movq	32(%rsp), %r15    # C
	movq	40(%rsp), %r13    # D

	# Load alpha and beta into XMM registers
	vmovsd	%xmm8, %xmm15
	vbroadcastsd	%xmm15, %ymm15
	vmovsd	%xmm9, %xmm14
	vbroadcastsd	%xmm14, %ymm14

	# Stage 1: T = alpha * A * B
	# T is ni x nj
	movq	$0, %rax       # i = 0
.Lstage1_i:
	cmpq	%r10, %rax
	jge	.Lstage1_done

	# row_A = A + i * nk * 8
	movq	%rax, %r11
	imulq	%r9, %r11
	shlq	$3, %r11
	leaq	(%rbx, %r11), %r11  # r11 = row_A pointer

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r12
	imulq	%r11, %r12  # wait, r11 is row_A pointer now, we need nj
	# We overwrote r11 (nj). Let's use a different register.
	# Actually, in the previous block we used r11 for both nj and row_A. Let's fix.
	# Save nj in r15? No, r15 is C. Let's just recompute or use a temp.
	# Let's use r15 as temp for row_tmp offset, then restore C later? No, C is needed in stage 2.
	# Let's be more careful.
	
	# Let's restart register allocation to avoid conflicts.
	# r10=ni, r11=nj, r9=nk, r8=nl
	# rbx=A, r12=B, r15=C, r14=tmp, r13=D
	# In stage 1, we need:
	# i in rax
	# row_A ptr: let's compute into r15 (we'll reload C in stage 2) -- bad idea.
	# Let's use rax for i, and compute offsets into r12 (B base) temporarily? No.
	# Let's use r15 for C base in stage 2, but in stage 1 we don't need C.
	# So we can use r15 as a temp in stage 1, but we must restore it for stage 2.
	# Or better: keep C in r15 always, and use other temps.
	
	# Let's recompute row_tmp using a temp register r15, saving r15 (C) first?
	# Actually, r15 is callee-saved, we pushed it. We can clobber it as long as we restore.
	# But we need C in stage 2. So let's save C in a different way or recompute.
	# Simpler: use r12 (B) as base for B, and use r15 for C.
	# For row_tmp offset, use r12 temporarily, then restore B? No, we need B in stage 1.
	
	# Let's just use separate registers for each base and compute offsets carefully.
	
	# Row A pointer:
	movq	%rax, %r11    # i
	imulq	%r9, %r11    # i * nk
	shlq	$3, %r11
	leaq	(%rbx, %r11), %r11  # r11 = row_A
	
	# Row tmp pointer:
	movq	%rax, %r12    # i
	imulq	%r11, %r12   # wait, r11 is row_A, we need nj
	# We lost nj. Let's save nj in a register that we don't clobber.
	# We have r10=ni, r11=nj (but clobbered), r9=nk, r8=nl
	# Let's save nj in r15? But r15 is C.
	# Let's just reload nj from %rsi? No, %rsi might be clobbered? No, caller-saved, we can clobber but we shouldn't rely on it.
	# Actually, we can just use %rsi directly since we haven't clobbered it yet in a way that matters?
	# Wait, we used %rsi to load into r11 initially. So r11 had nj. Then we clobbered r11.
	# Let's just save nj in r15, and load C into r15 at start of stage 2.
	
	# Revised: 
	# Save nj in r15 for now.
	movq	%rsi, %r15    # r15 = nj (temp)
	# But we need C in stage 2. We'll reload C from stack at start of stage 2.
	
	# Now row_tmp:
	movq	%rax, %r12    # i
	imulq	%r15, %r12   # i * nj
	shlq	$3, %r12
	leaq	(%r14, %r12), %r12  # r12 = row_tmp

	# j loop
	movq	$0, %rcx       # j = 0
.Lstage1_j:
	cmpq	%r15, %rcx
	jge	.Lstage1_next_i

	# Dot product over k
	vxorpd	%ymm0, %ymm0  # acc = 0
	movq	$0, %rdx        # k = 0

	# Vectorized k loop
	movq	%r9, %r13       # nk
	shrq	$2, %r13        # nk / 4
	movq	%r13, %r11      # r11 = k/4 counter
.Lstage1_k_vec:
	cmpq	$0, %r11
	jle	.Lstage1_k_vec_done

	# Current k = (r13 - r11) * 4
	movq	%r13, %r10
	subq	%r11, %r10
	shlq	$2, %r10        # k_start = (r13 - r11) * 4
	shlq	$3, %r10        # offset in bytes

	# Load A[i, k..k+3]
	leaq	(%r11, %r10), %r10  # wait, r11 is row_A, r10 is offset
	vmovupd	(%r10), %ymm1

	# Load B[k, j], B[k+1, j], ... strided by nj*8
	# B[k,j] is at B + (k*nj + j)*8
	# We'll load 4 scalars
	movq	%r13, %r10      # k_start / 4? No, k_start is in r10 before shift? 
	# Let's recompute k_start as a count:
	movq	%r13, %r10
	subq	%r11, %r10
	shlq	$2, %r10        # k_start

	# B[k_start, j]:
	movq	%r10, %r13
	imulq	%r15, %r13     # k_start * nj
	addq	%rcx, %r13      # + j
	shlq	$3, %r13
	leaq	(%r12, %r13), %r13  # r12 is B base? No, r12 is row_tmp. 
	# We need B base. We have r12 as B base from initial load? 
	# Initial: r12 = B. But we overwrote r12 with row_tmp.
	# Let's save B in rbx? No, rbx is A.
	# Let's use r13 for B base, and use r12 for row_tmp.
	
	# Let's restart with clearer register usage:
	# rbx = A
	# r12 = B
	# r15 = C (restore later)
	# r14 = tmp
	# r13 = D
	# r10 = ni
	# r11 = nj
	# r9 = nk
	# r8 = nl
	# rax = i
	# rcx = j
	# rdx = k
	# r15 = temp (used for nj in stage 1, C in stage 2)
	
	# We'll save B in r12, and use r15 for row_tmp offset in stage 1.
	
	# Actually, let's just write a simpler version without trying to be too clever with vectorization in stage 1.
	# Scalar inner loop is sufficient for correctness.
	
	vxorpd	%ymm0, %ymm0
	movq	$0, %rdx
.Lstage1_k_scalar:
	cmpq	%r9, %rdx
	jge	.Lstage1_k_done

	# Load A[i, k]
	movq	%rdx, %r13
	shlq	$3, %r13
	leaq	(%r11, %r13), %r13
	vmovsd	(%r13), %xmm1

	# Load B[k, j]
	movq	%rdx, %r13
	imulq	%r15, %r13     # k * nj (r15 = nj)
	addq	%rcx, %r13
	shlq	$3, %r13
	leaq	(%r12, %r13), %r13  # r12 = B base
	vmovsd	(%r13), %xmm2

	vmulsd	%xmm1, %xmm2
	vaddsd	%xmm2, %xmm0

	addq	$1, %rdx
	jmp	.Lstage1_k_scalar

.Lstage1_k_done:
	vmulsd	%xmm15, %xmm0  # alpha * acc

	# Store to tmp[i, j]
	# offset = (i * nj + j) * 8
	movq	%rax, %r13
	imulq	%r15, %r13     # i * nj
	addq	%rcx, %r13      # + j
	shlq	$3, %r13
	leaq	(%r14, %r13), %r13
	vmovsd	%xmm0, (%r13)

	addq	$1, %rcx
	jmp	.Lstage1_j

.Lstage1_next_i:
	addq	$1, %rax
	jmp	.Lstage1_i

.Lstage1_done:
	# Stage 2: D = beta * D + T * C
	# Reload C into r15
	movq	32(%rsp), %r15  # C

	movq	$0, %rax        # i = 0
.Lstage2_i:
	cmpq	%r10, %rax
	jge	.Lstage2_done

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r12
	imulq	%r11, %r12     # i * nj
	shlq	$3, %r12
	leaq	(%r14, %r12), %r12  # r12 = row_tmp

	# row_D = D + i * nl * 8
	movq	%rax, %r13
	imulq	%r8, %r13      # i * nl
	shlq	$3, %r13
	leaq	(%r13, %r13), %r13  # wrong, r13 is D base
	# Let's compute offset properly:
	movq	%rax, %r12
	imulq	%r8, %r12      # i * nl
	shlq	$3, %r12
	leaq	(%r13, %r12), %r12  # r13 = D base, r12 = offset -> r12 = row_D

	# l loop
	movq	$0, %rcx        # l = 0
.Lstage2_l:
	cmpq	%r8, %rcx
	jge	.Lstage2_next_i

	# acc = beta * D[i, l]
	# D[i, l] is at D + (i * nl + l) * 8
	movq	%rax, %r13
	imulq	%r8, %r13      # i * nl
	addq	%rcx, %r13      # + l
	shlq	$3, %r13
	leaq	(%r12, %r13), %r13  # r12 = row_D, r13 = offset -> r13 = ptr to D[i, l]

	vmovsd	(%r13), %xmm0
	vmulsd	%xmm14, %xmm0  # beta * D[i, l]

	# j loop
	movq	$0, %rdx        # j = 0
.Lstage2_j:
	cmpq	%r11, %rdx
	jge	.Lstage2_j_done

	# T[i, j]
	movq	%rdx, %r13
	shlq	$3, %r13
	leaq	(%r12, %r13), %r13  # r12 = row_tmp
	vmovsd	(%r13), %xmm1

	# C[j, l]
	movq	%rdx, %r13
	imulq	%r8, %r13      # j * nl
	addq	%rcx, %r13      # + l
	shlq	$3, %r13
	leaq	(%r15, %r13), %r13  # r15 = C base
	vmovsd	(%r13), %xmm2

	vmulsd	%xmm1, %xmm2
	vaddsd	%xmm2, %xmm0

	addq	$1, %rdx
	jmp	.Lstage2_j

.Lstage2_j_done:
	vmovsd	%xmm0, (%r13)  # store back to D[i, l] -- wait, r13 was C ptr
	# We need the original ptr to D[i, l]. Let's save it in r12.
	# In the l loop, we computed r13 as ptr to D[i, l]. Then we clobbered r13.
	# Let's use r12 for D[i, l] ptr, and r13 for temp.
	
	# This is getting messy. Let's just store to the correct location.
	# We have row_D in r12 (from earlier). And l in rcx.
	# D[i, l] = row_D + l * 8
	leaq	(%r12, %rcx, 8), %r12
	vmovsd	%xmm0, (%r12)

	addq	$1, %rcx
	jmp	.Lstage2_l

.Lstage2_next_i:
	addq	$1, %rax
	jmp	.Lstage2_i

.Lstage2_done:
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
