	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function
	.size	bicg, . - bicg

bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# Save arguments to callee-saved / designated registers
	movq	%rdi, %rbx       # rbx = m
	movq	%rsi, %r12      # r12 = n
	movq	%rdx, %r13      # r13 = A
	movq	%rcx, %r14      # r14 = s
	movq	%r8,  %r15      # r15 = q
	# r9 = p (kept in r9)
	movq	16(%rbp), %r8  # r8 = r (7th arg from stack)

	# === Zero out s[0..m-1] ===
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rax
	movq	%r14, %rcx
.Lzero_vec:
	cmpq	$4, %rax
	jb	.Lzero_scalar
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	testq	%rax, %rax
	jz	.Lzero_done
.Lzero_scalar_loop:
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.Lzero_scalar_loop
.Lzero_done:

	# === Main computation ===
	testq	%r12, %r12
	jz	.Ldone
	testq	%rbx, %rbx
	jz	.Ldone

	xorl	%eax, %eax       # i = 0

.Louter:
	# Compute A row pointer: &A[i*m]
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r13, %rcx), %rdx   # rdx = &A[i*m]

	# Load r[i] and broadcast to ymm4
	movq	%rax, %rcx
	shlq	$3, %rcx
	vbroadcastsd	%ymm4, (%r8, %rcx)

	# Initialize dot product accumulator
	vxorpd	%ymm3, %ymm3, %ymm3

	# Set up inner loop pointers
	movq	%r9, %rdi       # rdi = p running pointer
	movq	%r14, %rsi     # rsi = s running pointer
	movq	%rbx, %rcx     # rcx = remaining elements (m)

.Linner_vec:
	cmpq	$4, %rcx
	jb	.Linner_scalar

	vmovupd	(%rdx), %ymm1    # ymm1 = A row (4 doubles)
	vmovupd	(%rdi), %ymm2    # ymm2 = p (4 doubles)

	# ymm3 += ymm1 * ymm2  (dot product accumulation)
	vmulpd	%ymm2, %ymm1, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	# ymm5 = ymm1 * ymm4  (A_vec * r[i])
	vmulpd	%ymm4, %ymm1, %ymm5

	# s[j..j+3] += ymm5
	vaddpd	%ymm5, (%rsi), %ymm6
	vmovupd	%ymm6, (%rsi)

	addq	$32, %rdx
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Linner_vec

.Linner_scalar:
	testq	%rcx, %rcx
	jz	.Linner_done

.Linner_scalar_loop:
	vmovsd	(%rdx), %xmm1
	vmovsd	(%rdi), %xmm2

	# dot += a * p (low double of ymm3)
	vmulsd	%xmm2, %xmm1, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3

	# s[j] += a * r[i]
	vmulsd	%xmm4, %xmm1, %xmm5
	vaddsd	%xmm5, (%rsi), %xmm6
	vmovsd	%xmm6, (%rsi)

	addq	$8, %rdx
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.Linner_scalar_loop

.Linner_done:
	# Horizontal sum of ymm3 to get q[i]
	vextractf128	$1, %ymm3, %xmm5   # xmm5 = [c, d]
	addpd	%xmm3, %xmm5, %xmm5      # xmm5 = [a+c, b+d]
	movapd	%xmm5, %xmm6
	shufpd	$1, %xmm6, %xmm6         # xmm6 = [b+d, b+d]
	addsd	%xmm6, %xmm5, %xmm5      # xmm5 = [a+b+c+d, ...]

	# Store q[i]
	movq	%rax, %rcx
	shlq	$3, %rcx
	vmovsd	%xmm5, (%r15, %rcx)

	# Next i
	incq	%rax
	cmpq	%r12, %rax
	jb	.Louter

.Ldone:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack,"",@progbits
