	.file	"syrk.s"
	.text
	.globl	syrk
	.type	syrk, @function

syrk:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	# Save arguments
	# r12 = n, r13 = m, r14 = C, r15 = A
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movsd	%xmm0, -8(%rbp)    # alpha
	movsd	%xmm1, -16(%rbp)   # beta

	# Outer loop: i = 0 to n-1
	xorl	%ebx, %ebx

.Louter:
	cmpq	%r12, %rbx
	jge	.Ldone

	# r8 = &A[i][0] = A + i*m*8
	movq	%rbx, %r8
	imulq	%r13, %r8
	shlq	$3, %r8
	addq	%r15, %r8

	# Inner loop: j = 0 to i
	xorl	%r11d, %r11d

.Linner:
	cmpq	%rbx, %r11
	jg	.Lnext_i

	# r9 = &A[j][0] = A + j*m*8
	movq	%r11, %r9
	imulq	%r13, %r9
	shlq	$3, %r9
	addq	%r15, %r9

	# rax = &C[i][j] = C + (i*n + j)*8
	movq	%rbx, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	shlq	$3, %rax
	addq	%r14, %rax

	# --- Dot product of A[i] (r8) and A[j] (r9), length m (r13) ---
	vxorpd	%ymm0, %ymm0      # vector accumulator
	vxorpd	%xmm1, %xmm1      # scalar tail accumulator

	# Main vector loop: 4 doubles per iteration
	movq	%r13, %rcx
	shrl	$2, %rcx            # rcx = m / 4

.Lvloop:
	testq	%rcx, %rcx
	jz	.Lvloop_done
	vmovupd	(%r8), %ymm2
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r8
	addq	$32, %r9
	decq	%rcx
	jmp	.Lvloop

.Lvloop_done:
	# Scalar tail: m % 4 remaining elements
	movq	%r13, %rcx
	andl	$3, %ecx

.Ltail:
	testq	%rcx, %rcx
	jz	.Ltail_done
	vmovsd	(%r8), %xmm2
	vmulsd	(%r9), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jmp	.Ltail

.Ltail_done:
	# Reduce ymm0 = [a, b, c, d] to scalar sum
	vextractf128	$1, %ymm0, %xmm4   # xmm4 = [c, d]
	vextractf128	$0, %ymm0, %xmm5   # xmm5 = [a, b]
	vaddpd	%xmm4, %xmm5, %xmm5     # xmm5 = [a+c, b+d]
	vhaddpd	%xmm5, %xmm5, %xmm5    # xmm5[0] = a+b+c+d
	vaddsd	%xmm1, %xmm5, %xmm5     # xmm5[0] = full dot product

	# C[i][j] = alpha * dot + beta * C[i][j]
	movsd	-8(%rbp), %xmm1          # alpha
	movsd	-16(%rbp), %xmm2         # beta
	movsd	(%rax), %xmm3            # old C[i][j]

	vmulsd	%xmm5, %xmm1, %xmm1     # alpha * dot
	vmulsd	%xmm3, %xmm2, %xmm2     # beta * C[i][j]
	vaddsd	%xmm2, %xmm1, %xmm1     # alpha*dot + beta*C
	movsd	%xmm1, (%rax)           # store C[i][j]

	incl	%r11d
	jmp	.Linner

.Lnext_i:
	incl	%ebx
	jmp	.Louter

.Ldone:
	vzeroupper
	addq	$24, %rsp
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
