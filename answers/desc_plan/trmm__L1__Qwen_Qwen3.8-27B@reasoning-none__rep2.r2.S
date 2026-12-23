	.file	"trmm.S"
	.globl	trmm
	.text
	.p2align	4
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# Save caller-provided alpha from %xmm0 to a callee-saved %xmm6
	movdqa	%xmm6, 8(%rsp)
	movsd	%xmm0, %xmm6

	# Arguments
	movq	%rdi, %r12        # r12 = m
	movq	%rsi, %r13        # r13 = n
	movq	%rcx, %rbp        # rbp = A
	movq	%r8,  %r15        # r15 = B

	# Strides in bytes
	movq	%r12, %rax
	shlq	$3, %rax           # rax = m * 8  (A row stride)
	movq	%r13, %rbx
	shlq	$3, %rbx           # rbx = n * 8  (B row stride)

	# Outer loop: i = 0 .. m-1
	movq	$0, %r14
.Louter:
	cmpq	%r12, %r14
	jge	.Ldone

	# Inner loop over j, processing 4 doubles at a time with AVX
	movq	$0, %r11           # j
.Ljloop:
	cmpq	%r13, %r11
	jge	.Lnext_i

	# Check if we have at least 4 doubles remaining in this row
	movq	%r13, %r10
	subq	%r11, %r10
	cmpq	$4, %r10
	jl	.Ltail

	# Compute base address of B[i][j]
	movq	%r14, %r9
	imulq	%rbx, %r9          # r9 = i * (n*8)
	movq	%r11, %r10
	shlq	$3, %r10            # r10 = j * 8
	addq	%r15, %r9           # r9 = B + i*n*8 + j*8

	# Load B[i][j..j+3] into accumulator
	vmovupd	%ymm0, (%r9)

	# Initialize sum vector to zero
	vpxor	%ymm1, %ymm1, %ymm1

	# k loop: k = i+1 .. m-1
	movq	%r14, %r11
	addq	$1, %r11           # k starts at i+1
	movq	%r14, %r8
	shlq	$3, %r8            # r8 = i * 8 (offset into A column i)
	movq	%r14, %r10
.Lkloop:
	cmpq	%r12, %r11
	jge	.Lkdone

	# A[k][i] address: A + k*(m*8) + i*8
	movq	%r11, %rax
	imulq	%rax, %rax
	addq	%rbp, %rax
	addq	%r8, %rax

	# Broadcast A[k][i] to all 4 lanes
	vmovddup	%ymm2, (%rax)

	# B[k][j..j+3] address: B + k*(n*8) + j*8
	movq	%r11, %rax
	imulq	%rbx, %rax
	addq	%r15, %rax
	addq	%r10, %rax

	vmovupd	%ymm3, (%rax)

	# sum += A[k][i] * B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm1, %ymm4, %ymm1

	addq	$1, %r11
	jmp	.Lkloop
.Lkdone:

	# B[i][j..j+3] = alpha * (B[i][j..j+3] + sum)
	vaddpd	%ymm0, %ymm1, %ymm0
	vmulpd	%xmm6, %ymm0, %ymm0
	vmovupd	(%r9), %ymm0

	addq	$4, %r11
	jmp	.Ljloop

.Ltail:
	# Handle remaining 1-3 columns scalarly
.Ltail_j:
	cmpq	%r13, %r14
	jge	.Lnext_i

	# B[i][j] address
	movq	%r14, %rax
	imulq	%rbx, %rax         # i * (n*8)
	movq	%r14, %rcx
	shlq	$3, %rcx            # j * 8
	addq	%r15, %rax          # B + i*n*8 + j*8

	movsd	%xmm0, (%rax)

	vxorps	%xmm1, %xmm1

	# k loop for scalar column
	movq	%r14, %r11
	addq	$1, %r11
	movq	%r14, %r8
	shlq	$3, %r8
.Ltail_k:
	cmpq	%r12, %r11
	jge	.Ltail_kdone

	# A[k][i]
	movq	%r11, %rax
	imulq	%rax, %rax
	addq	%rbp, %rax
	addq	%r8, %rax
	movsd	%xmm2, (%rax)

	# B[k][j]
	movq	%r11, %rax
	imulq	%rbx, %rax
	addq	%r15, %rax
	addq	%rcx, %rax
	movsd	%xmm3, (%rax)

	# sum += A[k][i] * B[k][j]
	mulsd	%xmm3, %xmm2, %xmm3
	addsd	%xmm1, %xmm3, %xmm1

	addq	$1, %r11
	jmp	.Ltail_k
.Ltail_kdone:

	# B[i][j] = alpha * (B[i][j] + sum)
	addsd	%xmm0, %xmm1, %xmm0
	mulsd	%xmm6, %xmm0, %xmm0
	movsd	%xmm0, (%rax)

	addq	$1, %r14
	jmp	.Ltail_j

.Lnext_i:
	addq	$1, %r14
	jmp	.Louter

.Ldone:
	movdqa	8(%rsp), %xmm6
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
