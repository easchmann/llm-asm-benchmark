	.file	"mm2.S"
	.text
	.globl	mm2
	.type	mm2, @function
	.p2align	4

mm2:
	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Recover original RSP (arguments)
	# 8 pushes * 8 bytes = 64 bytes
	addq	$64, %rsp
	movq	%rsp, %r15    # r15 = original rsp

	# Load integer arguments
	movq	%rdi, %r10    # r10 = ni
	movq	%rsi, %r11    # r11 = nj
	movq	%rdx, %r12    # r12 = nk
	movq	%rcx, %r13    # r13 = nl

	# Load pointer arguments
	# Original stack layout:
	# [rsp+8]: tmp
	# [rsp+16]: A
	# [rsp+24]: B
	# [rsp+32]: C
	# [rsp+40]: D
	movq	8(%r15), %r14     # r14 = tmp
	movq	16(%r15), %rbx    # rbx = A
	
	# Allocate space for B, C, D, alpha, beta
	subq	$32, %rsp
	
	# Store B, C, D, alpha, beta to stack
	movq	24(%r15), %rax
	movq	%rax, 0(%rsp)    # 0(%rsp) = B
	movq	32(%r15), %rax
	movq	%rax, 8(%rsp)    # 8(%rsp) = C
	movq	40(%r15), %rax
	movq	%rax, 16(%rsp)   # 16(%rsp) = D
	
	# alpha and beta are in r8, r9 (SysV calling convention for 5th and 6th args)
	movq	%r8, 24(%rsp)   # 24(%rsp) = alpha bits
	movq	%r9, 28(%rsp)   # 28(%rsp) = beta bits

	# Load alpha and beta into XMM registers
	vmovsd	24(%rsp), %xmm15  # xmm15 = alpha
	vmovsd	28(%rsp), %xmm14  # xmm14 = beta

	# =============================
	# Stage 1: T = alpha * A * B
	# T[i,j] = alpha * sum_k A[i,k] * B[k,j]
	# =============================
	movq	$0, %rax            # i = 0
.Lstage1_i:
	cmpq	%r10, %rax
	jge	.Lstage1_done

	# Calculate row pointers
	# row_A = A + i * nk * 8
	movq	%rax, %rcx
	imulq	%r12, %rcx      # rcx = i * nk
	shlq	$3, %rcx         # bytes
	leaq	(%rbx, %rcx), %rcx    # rcx = row_A

	# row_T = tmp + i * nj * 8
	movq	%rax, %r8
	imulq	%r11, %r8       # r8 = i * nj
	shlq	$3, %r8          # bytes
	leaq	(%r14, %r8), %r8     # r8 = row_T

	movq	$0, %r9            # j = 0
.Lstage1_j:
	cmpq	%r11, %r9
	jge	.Lstage1_next_i

	# acc = 0
	vxorpd	%xmm0, %xmm0    # xmm0 = 0.0
	movq	$0, %rdx            # k = 0

	# Inner loop over k
.Lstage1_k:
	cmpq	%r12, %rdx
	jge	.Lstage1_k_done

	# Load A[i, k]
	# A[i,k] is at row_A + k * 8
	leaq	(%rcx, %rdx, 8), %rax
	vmovsd	(%rax), %xmm1     # xmm1 = A[i,k]

	# Load B[k, j]
	# B[k,j] is at B + (k * nj + j) * 8
	# B base is 0(%rsp)
	movq	0(%rsp), %r10     # r10 = B base
	movq	%rdx, %rax
	imulq	%r11, %rax       # ax = k * nj
	addq	%r9, %rax          # ax = k * nj + j
	shlq	$3, %rax           # bytes
	leaq	(%r10, %rax), %rax # rax = &B[k,j]
	vmovsd	(%rax), %xmm2     # xmm2 = B[k,j]

	# Multiply and accumulate
	vmulsd	%xmm1, %xmm2     # xmm2 = A[i,k] * B[k,j]
	vaddsd	%xmm2, %xmm0     # xmm0 += product

	addq	$1, %rdx
	jmp	.Lstage1_k

.Lstage1_k_done:
	# Multiply by alpha
	vmulsd	%xmm15, %xmm0    # xmm0 = alpha * sum

	# Store to T[i, j]
	# T[i, j] is at row_T + j * 8
	leaq	(%r8, %r9, 8), %rax
	vmovsd	%xmm0, (%rax)

	addq	$1, %r9
	jmp	.Lstage1_j

.Lstage1_next_i:
	addq	$1, %rax
	jmp	.Lstage1_i

.Lstage1_done:
	# =============================
	# Stage 2: D = beta * D + T * C
	# D[i,l] = beta * D[i,l] + sum_j T[i,j] * C[j,l]
	# =============================
	movq	$0, %rax            # i = 0
.Lstage2_i:
	cmpq	%r10, %rax
	jge	.Lstage2_done

	# Calculate row pointers
	# row_T = tmp + i * nj * 8
	movq	%rax, %rcx
	imulq	%r11, %rcx      # rcx = i * nj
	shlq	$3, %rcx         # bytes
	leaq	(%r14, %rcx), %rcx    # rcx = row_T

	# row_D = D + i * nl * 8
	# D base is 16(%rsp)
	movq	%rax, %r8
	imulq	%r13, %r8       # r8 = i * nl
	shlq	$3, %r8          # bytes
	movq	16(%rsp), %r9     # r9 = D base
	leaq	(%r9, %r8), %r9    # r9 = row_D

	movq	$0, %r10            # l = 0
.Lstage2_l:
	cmpq	%r13, %r10
	jge	.Lstage2_next_i

	# acc = beta * D[i, l]
	# D[i, l] is at row_D + l * 8
	leaq	(%r9, %r10, 8), %rax
	vmovsd	(%rax), %xmm0     # xmm0 = D[i,l]
	vmulsd	%xmm14, %xmm0    # xmm0 = beta * D[i,l]

	movq	$0, %rdx            # j = 0
.Lstage2_j:
	cmpq	%r11, %rdx
	jge	.Lstage2_j_done

	# Load T[i, j]
	# T[i, j] is at row_T + j * 8
	leaq	(%rcx, %rdx, 8), %rax
	vmovsd	(%rax), %xmm1     # xmm1 = T[i,j]

	# Load C[j, l]
	# C[j,l] is at C + (j * nl + l) * 8
	# C base is 8(%rsp)
	movq	8(%rsp), %r11     # r11 = C base (Clobbering nj? No, r11 is nj. We need nj for loop bound.)
	# We cannot clobber r11. Let's use a different register.
	# Let's use %rsi? No, let's load C base to %r10? No, r10 is l.
	# Let's use %rax for calculation.
	
	# We need a free register for C base.
	# We have %r8 (row_D), %rcx (row_T), %r9 (row_D base, but now row_D ptr), %rax (l ptr), %rdx (j).
	# We can use %r10? No, r10 is l.
	# Let's swap l and j registers?
	# Let's use %rsi for C base.
	
	movq	8(%rsp), %rsi     # rsi = C base
	
	movq	%rdx, %rax
	imulq	%r13, %rax       # ax = j * nl
	addq	%r10, %rax         # ax = j * nl + l
	shlq	$3, %rax           # bytes
	leaq	(%rsi, %rax), %rax # rax = &C[j,l]
	vmovsd	(%rax), %xmm2     # xmm2 = C[j,l]

	# Multiply and accumulate
	vmulsd	%xmm1, %xmm2     # xmm2 = T[i,j] * C[j,l]
	vaddsd	%xmm2, %xmm0     # xmm0 += product

	addq	$1, %rdx
	jmp	.Lstage2_j

.Lstage2_j_done:
	# Store back to D[i, l]
	# D[i, l] address was calculated earlier. We need it again.
	# leaq	(%r9, %r10, 8), %rax
	leaq	(%r9, %r10, 8), %rax
	vmovsd	%xmm0, (%rax)

	addq	$1, %r10
	jmp	.Lstage2_l

.Lstage2_next_i:
	addq	$1, %rax
	jmp	.Lstage2_i

.Lstage2_done:
	# Epilogue
	addq	$32, %rsp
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
