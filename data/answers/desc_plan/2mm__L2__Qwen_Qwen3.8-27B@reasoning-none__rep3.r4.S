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

	# Save stack pointer for arguments
	movq	%rsp, %r15    # r15 = base of saved regs + args

	# Load arguments
	# Original rsp was after pushes. Let's use r15 which points to after pushes.
	# Pushes: rbp(8), rbx(8), r12(8), r13(8), r14(8), r15(8), r10(8), r11(8) = 64 bytes.
	# So original rsp is r15 + 64.
	addq	$64, %r15     # r15 = original rsp

	# Args are at:
	# r15+8: tmp
	# r15+16: A
	# r15+24: B
	# r15+32: C
	# r15+40: D

	movq	%rdi, %r10    # ni
	movq	%rsi, %r11    # nj
	movq	%rdx, %r12    # nk
	movq	%rcx, %r13    # nl

	# Load pointers
	movq	8(%r15), %r14     # r14 = tmp
	movq	16(%r15), %rbx    # rbx = A
	movq	24(%r15), %r15    # r15 = B
	movq	32(%r15), %r12    # Wait, r12 is nk. Let's use different regs.
	# We need to be careful with register allocation.
	# Callee saved: rbx, r12-r15, r10, r11
	# We have 7 regs.
	# Need: ni, nj, nk, nl, tmp, A, B, C, D (9 values)
	# ni=r10, nj=r11, nk=r12, nl=r13, tmp=r14
	# A=rbx
	# B, C, D must go to stack or we reuse regs in stages.
	# Let's put B, C, D on stack in a scratch area.
	subq	$24, %rsp

	movq	%r8, 0(%rsp)    # save alpha (bits)
	movq	%r9, 8(%rsp)    # save beta (bits)
	movq	24(%r15), 16(%rsp) # B
	movq	32(%r15), 24(%rsp) # C
	movq	40(%r15), 32(%rsp) # D

	# Now:
	# r10 = ni
	# r11 = nj
	# r12 = nk
	# r13 = nl
	# r14 = tmp
	# rbx = A
	# 0(%rsp) = alpha bits
	# 8(%rsp) = beta bits
	# 16(%rsp) = B
	# 24(%rsp) = C
	# 32(%rsp) = D

	# Load alpha and beta into XMM regs
	vmovsd	0(%rsp), %xmm0
	vbroadcastsd	%xmm0, %ymm0  # ymm0 = alpha

	vmovsd	8(%rsp), %xmm1
	vbroadcastsd	%xmm1, %ymm1  # ymm1 = beta

	# =============================
	# Stage 1: T = alpha * A * B
	# T[i,j] = alpha * sum_k A[i,k] * B[k,j]
	# =============================
	movq	$0, %rax
.Lstage1_i:
	cmpq	%r10, %rax
	jge	.Lstage1_done

	# row_A = A + i * nk * 8
	movq	%rax, %r8
	imulq	%r12, %r8
	shlq	$3, %r8
	leaq	(%rbx, %r8), %r8    # r8 = row_A

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r9
	imulq	%r11, %r9
	shlq	$3, %r9
	leaq	(%r14, %r9), %r9    # r9 = row_tmp

	movq	$0, %rcx            # j = 0
.Lstage1_j:
	cmpq	%r11, %rcx
	jge	.Lstage1_next_i

	# acc = 0
	vxorpd	%xmm2, %xmm2
	movq	$0, %rdx            # k = 0

	# Inner loop over k
.Lstage1_k:
	cmpq	%r12, %rdx
	jge	.Lstage1_k_done

	# A[i, k] is at row_A + k * 8
	leaq	(%r8, %rdx, 8), %r10
	vmovsd	(%r10), %xmm3

	# B[k, j] is at B + (k * nj + j) * 8
	# B is at 16(%rsp)
	movq	%rdx, %r12
	imulq	%r11, %r12         # k * nj
	addq	%rcx, %r12          # + j
	shlq	$3, %r12
	leaq	16(%rsp, %r12), %r12 # r12 = ptr to B[k,j]
	vmovsd	(%r12), %xmm4

	vmulsd	%xmm3, %xmm4
	vaddsd	%xmm4, %xmm2

	addq	$1, %rdx
	jmp	.Lstage1_k

.Lstage1_k_done:
	# Multiply by alpha
	vmulsd	%xmm0, %xmm2

	# Store to tmp[i, j]
	# tmp[i, j] is at row_tmp + j * 8
	leaq	(%r9, %rcx, 8), %r10
	vmovsd	%xmm2, (%r10)

	addq	$1, %rcx
	jmp	.Lstage1_j

.Lstage1_next_i:
	addq	$1, %rax
	jmp	.Lstage1_i

.Lstage1_done:
	# =============================
	# Stage 2: D = beta * D + T * C
	# D[i,l] = beta * D[i,l] + sum_j T[i,j] * C[j,l]
	# =============================
	movq	$0, %rax
.Lstage2_i:
	cmpq	%r10, %rax
	jge	.Lstage2_done

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r8
	imulq	%r11, %r8
	shlq	$3, %r8
	leaq	(%r14, %r8), %r8    # r8 = row_tmp

	# row_D = D + i * nl * 8
	# D is at 32(%rsp)
	movq	%rax, %r9
	imulq	%r13, %r9
	shlq	$3, %r9
	leaq	32(%rsp, %r9), %r9  # r9 = row_D

	movq	$0, %rcx            # l = 0
.Lstage2_l:
	cmpq	%r13, %rcx
	jge	.Lstage2_next_i

	# acc = beta * D[i, l]
	leaq	(%r9, %rcx, 8), %r10
	vmovsd	(%r10), %xmm0     # D[i,l]
	vmulsd	%xmm1, %xmm0      # beta * D[i,l]

	movq	$0, %rdx            # j = 0
.Lstage2_j:
	cmpq	%r11, %rdx
	jge	.Lstage2_j_done

	# T[i, j] is at row_tmp + j * 8
	leaq	(%r8, %rdx, 8), %r12
	vmovsd	(%r12), %xmm2     # T[i,j]

	# C[j, l] is at C + (j * nl + l) * 8
	# C is at 24(%rsp)
	movq	%rdx, %r13
	imulq	%r13, %r13         # j * nl
	addq	%rcx, %r13          # + l
	shlq	$3, %r13
	leaq	24(%rsp, %r13), %r13 # r13 = ptr to C[j,l]
	vmovsd	(%r13), %xmm3

	vmulsd	%xmm2, %xmm3
	vaddsd	%xmm3, %xmm0

	addq	$1, %rdx
	jmp	.Lstage2_j

.Lstage2_j_done:
	# Store back to D[i, l]
	vmovsd	%xmm0, (%r10)

	addq	$1, %rcx
	jmp	.Lstage2_l

.Lstage2_next_i:
	addq	$1, %rax
	jmp	.Lstage2_i

.Lstage2_done:
	# Epilogue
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
