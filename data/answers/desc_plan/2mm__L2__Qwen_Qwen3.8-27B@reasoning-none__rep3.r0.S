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
	subq	$48, %rsp  # stack for alpha, beta, and tmp pointer

	movsd	%xmm8, -8(%rbp)  # alpha
	movsd	%xmm9, -16(%rbp) # beta

	# Load pointers from stack
	movq	-24(%rbp), %r15  # C
	movq	-32(%rbp), %rbx  # A
	movq	-40(%rbp), %r12  # B
	movq	-48(%rbp), %r13  # D
	movq	-56(%rbp), %r14  # tmp (wait, offset is wrong, let's re-calculate)

	# Prologue stack layout:
	# rbp+8: ni (rdi)
	# rbp+16: nj (rsi)
	# rbp+24: nk (rdx)
	# rbp+32: nl (rcx)
	# rbp+40: alpha (r8)
	# rbp+48: beta (r9)
	# rbp+56: tmp
	# rbp+64: A
	# rbp+72: B
	# rbp+80: C
	# rbp+88: D

	# Let's redo the loading properly
	movq	56(%rbp), %r14  # tmp
	movq	64(%rbp), %rbx  # A
	movq	72(%rbp), %r12  # B
	movq	80(%rbp), %r15  # C
	movq	88(%rbp), %r13  # D

	movq	8(%rbp), %rax   # ni
	movq	16(%rbp), %rcx  # nj
	movq	24(%rbp), %rdx  # nk
	movq	32(%rbp), %r8   # nl

	# Load alpha and beta into xmm15 and xmm14
	movsd	-8(%rbp), %xmm15
	movsd	-16(%rbp), %xmm14
	vbroadcastsd	%xmm15, %ymm15
	vbroadcastsd	%xmm14, %ymm14

	# Stage 1: T = alpha * A * B
	# i loop
	movq	$0, %rax
.Lstage1_i:
	cmpq	%rax, 8(%rbp)
	je	.Lstage1_done

	# row_A = A + i * nk * 8
	movq	%rax, %r9
	imulq	24(%rbp), %r9  # ni * nk
	shlq	$3, %r9
	leaq	(%rbx, %r9), %r9  # row_A

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r11
	imulq	16(%rbp), %r11
	shlq	$3, %r11
	leaq	(%r14, %r11), %r11  # row_tmp

	# j loop
	movq	$0, %rcx
.Lstage1_j:
	cmpq	%rcx, 16(%rbp)
	je	.Lstage1_next_i

	# k loop for dot product
	vxorps	%ymm0, %ymm0  # acc = 0
	movq	$0, %rdx
	movq	%rcx, %r10  # j index for B offset

	# Main loop for k, step 4
	movq	24(%rbp), %r11  # nk
	shrq	$2, %r11  # nk / 4
	movq	%r11, %rdx
.Lstage1_k:
	cmpq	$0, %rdx
	jle	.Lstage1_k_done

	# Load 4 A elements: A[k..k+3]
	# We need to track current k index. Let's use %rax as k counter? No, %rax is i.
	# Let's use a separate counter.
	# Let's restart k loop logic properly.
	movq	$0, %rdx  # k = 0
.Lstage1_k_inner:
	movq	24(%rbp), %r11
	movq	%rdx, %r10
	shlq	$2, %r10
	cmpq	%r10, %r11
	jge	.Lstage1_k_done

	# k is current index in %rdx
	# Load A row + k
	movq	%rdx, %r10
	shlq	$3, %r10
	leaq	(%r9, %r10), %r10  # ptr to A[k]
	vmovupd	(%r10), %ymm1

	# Load B elements: B[k,j], B[k+1,j], ...
	# B is nk x nj. Element (k,j) is at k*nj + j.
	movq	%rdx, %r10
	imulq	16(%rbp), %r10  # k * nj
	movq	%rcx, %r11  # j
	addq	%r10, %r11
	shlq	$3, %r11
	leaq	(%r12, %r11), %r11  # ptr to B[k,j]

	# B[k+1,j] is at r11 + nj*8
	# B[k+2,j] is at r11 + 2*nj*8
	# B[k+3,j] is at r11 + 3*nj*8
	movq	16(%rbp), %r10
	shlq	$3, %r10  # nj * 8

	vmovupd	(%r11), %ymm2  # B[k,j]
	vmovupd	(%r11, %r10), %ymm3  # B[k+1,j]
	vmovupd	(%r11, %r10, 2), %ymm4  # B[k+2,j]
	vmovupd	(%r11, %r10, 3), %ymm5  # B[k+3,j]

	vmulpd	%ymm1, %ymm2
	vaddpd	%ymm2, %ymm0
	vmulpd	%ymm1, %ymm3
	vaddpd	%ymm3, %ymm0
	vmulpd	%ymm1, %ymm4
	vaddpd	%ymm4, %ymm0
	vmulpd	%ymm1, %ymm5
	vaddpd	%ymm5, %ymm0

	addq	$4, %rdx
	jmp	.Lstage1_k_inner

.Lstage1_k_done:
	# Handle remainder
	movq	24(%rbp), %r11
	movq	%rdx, %r10
	shlq	$3, %r10
	cmpq	%r10, %r11
	je	.Lstage1_mul_alpha

.Lstage1_k_rem:
	movq	%rdx, %r10
	shlq	$3, %r10
	leaq	(%r9, %r10), %r10  # A[k]
	vmovsd	(%r10), %xmm1

	movq	%rdx, %r10
	imulq	16(%rbp), %r10
	addq	%rcx, %r10  # k*nj + j
	shlq	$3, %r10
	leaq	(%r12, %r10), %r10  # B[k,j]
	vmovsd	(%r10), %xmm2

	vmulsd	%xmm1, %xmm2
	vaddsd	%xmm2, %xmm0

	addq	$1, %rdx
	movq	24(%rbp), %r11
	movq	%rdx, %r10
	shlq	$3, %r10
	cmpq	%r10, %r11
	jne	.Lstage1_k_rem

.Lstage1_mul_alpha:
	vmovupd	%ymm0, %ymm0  # ensure ymm0 is valid
	vunpcklpd	%ymm0, %ymm1  # low 2
	vunpckhpd	%ymm0, %ymm2  # high 2
	vmulsd	-8(%rbp), %xmm1  # alpha * low1
	vmulsd	-8(%rbp), %xmm2  # alpha * low2? Wait, ymm1 has [elem0, elem2]
	# Actually, let's just multiply the whole ymm by alpha.
	vbroadcastsd	%xmm15, %ymm1
	vmulpd	%ymm0, %ymm1

	# Store to tmp[i,j]
	movq	%rcx, %r10
	shlq	$3, %r10
	leaq	(%r11, %r10), %r10
	vmovsd	%ymm1, (%r10)

	addq	$1, %rcx
	jmp	.Lstage1_j

.Lstage1_next_i:
	addq	$1, %rax
	jmp	.Lstage1_i

.Lstage1_done:

	# Stage 2: D = beta * D + T * C
	# i loop
	movq	$0, %rax
.Lstage2_i:
	cmpq	%rax, 8(%rbp)
	je	.Lstage2_done

	# row_tmp = tmp + i * nj * 8
	movq	%rax, %r9
	imulq	16(%rbp), %r9
	shlq	$3, %r9
	leaq	(%r14, %r9), %r9  # row_tmp

	# row_D = D + i * nl * 8
	movq	%rax, %r11
	imulq	32(%rbp), %r11
	shlq	$3, %r11
	leaq	(%r13, %r11), %r11  # row_D

	# Process columns in chunks of 4
	movq	$0, %rcx  # l = 0
	movq	32(%rbp), %rdx  # nl
	shrq	$2, %rdx  # nl / 4
	movq	%rdx, %r10  # number of 4-column blocks

.Lstage2_l_block:
	cmpq	$0, %r10
	jle	.Lstage2_l_tail

	# Initialize 4 accumulators with beta * D[i, l..l+3]
	movq	%rcx, %r11
	shlq	$3, %r11
	leaq	(%r13, %r11, 8), %r12  # D row + l*8? No, row_D is already offset.
	leaq	(%r11), %r12
	leaq	(%r11), %r12  # Wait, row_D is at r11.
	leaq	(%r11), %r12
	addq	%rcx, %r12  # l
	shlq	$3, %r12
	leaq	(%r13, %r12, 8), %r12  # wrong, r13 is base.

	# Let's use row_D pointer directly.
	leaq	(%r11), %r12
	addq	%rcx, %r12
	shlq	$3, %r12
	leaq	(%r12), %r12  # pointer to D[i,l]
	vmovupd	(%r12), %ymm3
	vmovupd	(%r12, 16), %ymm4
	vmulpd	%ymm14, %ymm3  # beta * D
	vmulpd	%ymm14, %ymm4

	# j loop
	movq	$0, %rax  # j = 0 (reuse rax? no, rax is i. use r10? no. use r15? no. use r9?)
	# Let's use %r10 for j, but r10 is block counter.
	# Use %r15 for j? r15 is C base.
	# Let's use %r8 for j? r8 is nl.
	# Let's use %r11 for j? r11 is D row.
	# Let's use %r12 for j? r12 is D ptr.
	# Let's use %rcx for j? rcx is l.
	# Let's use %rdx for j? rdx is nl.
	# Let's use %rbx for j? rbx is A base.
	# Let's use %r13 for j? r13 is D base.
	# We need a free GPR.
	# Free: r10 (after block count?), r11 (after D row?), r12 (after ptr?)
	# Let's re-use registers carefully.
	# rax: i
	# r9: row_tmp
	# r11: row_D
	# rcx: l
	# r10: block count
	# r15: C base
	# Let's use r8 for j.
	movq	$0, %r8  # j = 0
.Lstage2_j:
	cmpq	%r8, 16(%rbp)
	je	.Lstage2_j_done

	# Load t = tmp[i,j]
	movq	%r8, %r10
	shlq	$3, %r10
	leaq	(%r9, %r10), %r10
	vmovsd	(%r10), %xmm10
	vbroadcastsd	%xmm10, %ymm10

	# Load C row j: C[j, l..l+3]
	movq	%r8, %r10
	imulq	32(%rbp), %r10  # j * nl
	addq	%rcx, %r10  # + l
	shlq	$3, %r10
	leaq	(%r15, %r10), %r10
	vmovupd	(%r10), %ymm11
	vmovupd	(%r10, 16), %ymm12

	vmulpd	%ymm10, %ymm11
	vaddpd	%ymm11, %ymm3
	vmulpd	%ymm10, %ymm12
	vaddpd	%ymm12, %ymm4

	addq	$1, %r8
	jmp	.Lstage2_j

.Lstage2_j_done:
	# Store results
	vmovupd	%ymm3, (%r12)
	vmovupd	%ymm4, (%r12, 16)

	addq	$4, %rcx
	decq	%r10
	jmp	.Lstage2_l_block

.Lstage2_l_tail:
	# Handle remaining nl % 4 columns
	movq	32(%rbp), %r11
	movq	%rcx, %r10
	subq	%r10, %r11  # remaining = nl - l
	cmpq	$0, %r11
	jle	.Lstage2_next_i

	movq	%rcx, %r10
	shlq	$3, %r10
	leaq	(%r13, %r10, 8), %r12  # D[i, l]

	# Initialize tail accumulators (scalar)
	vmovsd	(%r12), %xmm3
	vmulsd	-16(%rbp), %xmm3  # beta * D

	# j loop
	movq	$0, %r8  # j = 0
.Lstage2_j_tail:
	cmpq	%r8, 16(%rbp)
	je	.Lstage2_j_tail_done

	# Load t = tmp[i,j]
	movq	%r8, %r10
	shlq	$3, %r10
	leaq	(%r9, %r10), %r10
	vmovsd	(%r10), %xmm10

	# Load C[j, l]
	movq	%r8, %r10
	imulq	32(%rbp), %r10
	addq	%rcx, %r10
	shlq	$3, %r10
	leaq	(%r15, %r10), %r10
	vmovsd	(%r10), %xmm11

	vmulsd	%xmm10, %xmm11
	vaddsd	%xmm11, %xmm3

	addq	$1, %r8
	jmp	.Lstage2_j_tail

.Lstage2_j_tail_done:
	vmovsd	%xmm3, (%r12)

.Lstage2_next_i:
	addq	$1, %rax
	jmp	.Lstage2_i

.Lstage2_done:
	addq	$48, %rsp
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
