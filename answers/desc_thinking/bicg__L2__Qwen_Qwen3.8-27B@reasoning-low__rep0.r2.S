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
	subq	$8, %rsp

	# Load arguments into callee-saved / spare registers
	movq	%rdi, %rbx       # rbx = m
	movq	%rsi, %r12      # r12 = n
	movq	%rdx, %r13      # r13 = A
	movq	%rcx, %r14      # r14 = s
	movq	%r8,  %r15      # r15 = q
	movq	%r9,  %r10      # r10 = p
	movq	16(%rbp), %r11  # r11 = r (7th arg, first stack arg)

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

	# Check for zero dimensions (defensive; problem says m,n >= 1)
	testq	%r12, %r12
	jz	.Ldone
	testq	%rbx, %rbx
	jz	.Ldone

	xorl	%eax, %eax       # i = 0

.Louter:
	# rdx = &A[i*m]  (byte offset = i * m * 8)
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r13, %rcx), %rdx   # rdx = &A[i*m]

	# Broadcast r[i] into ymm4
	movq	%rax, %rcx
	shlq	$3, %rcx
	vbroadcastsd	(%r11, %rcx), %ymm4

	# Initialize dot-product accumulators
	vxorpd	%ymm3, %ymm3, %ymm3    # vector accumulator for q[i]
	vxorpd	%xmm10, %xmm10, %xmm10 # scalar accumulator for q[i]

	# Set up inner-loop running pointers
	movq	%r10, %rdi       # rdi = p running pointer
	movq	%r14, %rsi      # rsi = s running pointer
	movq	%rbx,  %rcx      # rcx = m (remaining elements)

.Linner_vec:
	cmpq	$4, %rcx
	jb	.Linner_scalar

	# Load 4 doubles from A row and 4 doubles from p
	vmovupd	(%rdx), %ymm1
	vmovupd	(%rdi), %ymm2

	# Dot product: ymm3 += ymm1 * ymm2
	vmulpd	%ymm1, %ymm2, %ymm7
	vaddpd	%ymm3, %ymm7, %ymm3

	# s[j..j+3] += A[j..j+3] * r[i]
	vmulpd	%ymm1, %ymm4, %ymm5
	vmovupd	(%rsi), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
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

	# q_scalar_acc += A * p
	vmulsd	%xmm1, %xmm2, %xmm11
	vaddsd	%xmm10, %xmm11, %xmm10

	# s[j] += A * r[i]
	vmulsd	%xmm1, %xmm4, %xmm5
	vmovsd	(%rsi), %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%rsi)

	addq	$8, %rdx
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.Linner_scalar_loop

.Linner_done:
	# Horizontal sum of ymm3 (4 doubles) -> xmm5
	vextractf128	$1, %ymm3, %xmm5
	addpd	%xmm3, %xmm5
	movapd	%xmm5, %xmm6
	shufpd	$1, %xmm6, %xmm6
	addsd	%xmm6, %xmm5

	# Add scalar accumulator
	vaddsd	%xmm5, %xmm10, %xmm5

	# Store q[i]
	movq	%rax, %rcx
	shlq	$3, %rcx
	vmovsd	%xmm5, (%r15, %rcx)

	# Next i
	incq	%rax
	cmpq	%r12, %rax
	jb	.Louter

.Ldone:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack,"",@progbits
