	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.p2align 4
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# R8 = row stride in bytes, R9 = interior width/height.
	leaq	0(,%rsi,8), %r8
	leaq	-2(%rsi), %r9
	movq	%r8, %rbp
	negq	%rbp                    # RBP = -row stride

	vbroadcastsd	.LC0(%rip), %ymm0

.Ltime_loop:
	# First sweep: source A, destination B.
	movq	%rdx, %r10
	movq	%rcx, %r11
	movq	%r9, %rbx
	leaq	8(%r10,%r8), %r12       # Source element (1,1)
	leaq	8(%r11,%r8), %r13       # Destination element (1,1)

.Ls1_row_loop:
	movq	%r12, %r14
	movq	%r13, %r15
	movq	%r9, %rax
	shrq	$2, %rax                # Number of four-element vectors
	movq	%r9, %rsi
	andq	$3, %rsi                # Scalar tail length
	testq	%rax, %rax
	jz	.Ls1_tail_check

.Ls1_vector_loop:
	vmovupd	(%r14), %ymm1           # Center
	vmovupd	-8(%r14), %ymm2         # Left
	vmovupd	8(%r14), %ymm3          # Right
	vmovupd	(%r14,%r8), %ymm4       # Down
	vmovupd	(%r14,%rbp), %ymm5      # Up
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15)
	addq	$32, %r14
	addq	$32, %r15
	decq	%rax
	jne	.Ls1_vector_loop

.Ls1_tail_check:
	testq	%rsi, %rsi
	jz	.Ls1_row_done

.Ls1_scalar_loop:
	vmovsd	(%r14), %xmm1
	vmovsd	-8(%r14), %xmm2
	vmovsd	8(%r14), %xmm3
	vmovsd	(%r14,%r8), %xmm4
	vmovsd	(%r14,%rbp), %xmm5
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15)
	addq	$8, %r14
	addq	$8, %r15
	decq	%rsi
	jne	.Ls1_scalar_loop

.Ls1_row_done:
	addq	%r8, %r12
	addq	%r8, %r13
	decq	%rbx
	jne	.Ls1_row_loop

	# Second sweep: source B, destination A.
	movq	%rcx, %r10
	movq	%rdx, %r11
	movq	%r9, %rbx
	leaq	8(%r10,%r8), %r12
	leaq	8(%r11,%r8), %r13

.Ls2_row_loop:
	movq	%r12, %r14
	movq	%r13, %r15
	movq	%r9, %rax
	shrq	$2, %rax
	movq	%r9, %rsi
	andq	$3, %rsi
	testq	%rax, %rax
	jz	.Ls2_tail_check

.Ls2_vector_loop:
	vmovupd	(%r14), %ymm1
	vmovupd	-8(%r14), %ymm2
	vmovupd	8(%r14), %ymm3
	vmovupd	(%r14,%r8), %ymm4
	vmovupd	(%r14,%rbp), %ymm5
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15)
	addq	$32, %r14
	addq	$32, %r15
	decq	%rax
	jne	.Ls2_vector_loop

.Ls2_tail_check:
	testq	%rsi, %rsi
	jz	.Ls2_row_done

.Ls2_scalar_loop:
	vmovsd	(%r14), %xmm1
	vmovsd	-8(%r14), %xmm2
	vmovsd	8(%r14), %xmm3
	vmovsd	(%r14,%r8), %xmm4
	vmovsd	(%r14,%rbp), %xmm5
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15)
	addq	$8, %r14
	addq	$8, %r15
	decq	%rsi
	jne	.Ls2_scalar_loop

.Ls2_row_done:
	addq	%r8, %r12
	addq	%r8, %r13
	decq	%rbx
	jne	.Ls2_row_loop

	decq	%rdi
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
