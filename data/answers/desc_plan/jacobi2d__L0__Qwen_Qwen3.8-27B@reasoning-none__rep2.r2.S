	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	.section .rodata
	.align 8
	.Lc02:
		.long	0x9999999A
		.long	0x3FC9
	.section .text

jacobi2d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r14		# r14 = A base
	movq	%rcx, %r15		# r15 = B base
	movq	%r11, %rbx
	subq	$2, %rbx		# rbx = m = n - 2
	movq	%r11, %r12
	shlq	$3, %r12		# r12 = n * 8 = row stride in bytes

	# Load constant 0.2 into xmm5
	movsd	.Lc02(%rip), %xmm5
	vbroadcastsd	%xmm5, %ymm5

	movq	$0, %r13		# r13 = t (time step counter)

.Ltime:
	cmpq	%r13, %rdi
	jge	.Ldone

	# ---------- Substep 1: B[i*n+j] = 0.2 * (A...) ----------
	# src = A (r14), dst = B (r15)
	movq	%r14, %r12
	addq	%r12, %r12		# r12 = 2*n*8 (initial row_below offset)
	addq	$8, %r12		# r12 = ptr_src_next for i=0 (row 2, col 1)

	movq	%r14, %r13
	addq	$8, %r13		# r13 = ptr_src_prev for i=0 (row 0, col 1)

	movq	%r14, %rax
	addq	%r12, %r12		# rax = ptr_src_row for i=0 (row 1, col 1)
	addq	$8, %rax

	movq	%r15, %rdx
	addq	%r12, %rdx
	addq	$8, %rdx		# rdx = ptr_dst_row for i=0

	movl	$0, %ecx		# ecx = i
.Lir1:
	cmpl	%ebx, %ecx
	jge	.Lir1done

	movl	$0, %esi		# esi = j
.Liv1:
	cmpl	%ebx, %esi
	jge	.Lis1
	# Vector loop: process 4 doubles at a time
	movl	%esi, %edx
	addl	$4, %edx
	cmpl	%ebx, %edx
	jl	.Liv1
	# Scalar tail
	movl	%esi, %edx
	sall	$3, %edx		# edx = j*8
	movsd	(%rax, %rdx), %xmm0
	movsd	-8(%rax, %rdx), %xmm1
	movsd	8(%rax, %rdx), %xmm2
	movsd	(%r13, %rdx), %xmm3
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	movsd	(%r12, %rdx), %xmm3
	addsd	%xmm3, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	%xmm0, (%rdx, %rdx)
	incl	%esi
	jmp	.Liv1
.Lis1:
	movl	%esi, %edx
	sall	$3, %edx		# edx = j*8
	# Vector loop
	cmpl	$4, %esi
	cmpl	%ebx, %esi
	jle	.Liv1
	movl	%esi, %edx
	sall	$3, %edx		# edx = j*8
	vmovups	(%rax, %rdx), %ymm0
	vmovups	-8(%rax, %rdx), %ymm1
	vmovups	8(%rax, %rdx), %ymm2
	vmovups	(%r13, %rdx), %ymm3
	vmovups	(%r12, %rdx), %ymm4
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovups	%ymm0, (%rdx, %rdx)
	movl	$4, %esi
	addl	%esi, %esi
	cmpl	%ebx, %esi
	jle	.Liv1
	jmp	.Liv1

.Lir1done:
	# ---------- Substep 2: A[i*n+j] = 0.2 * (B...) ----------
	# src = B (r15), dst = A (r14)
	movq	%r15, %r12
	addq	%r12, %r12
	addq	$8, %r12		# ptr_src_next
	movq	%r15, %r13
	addq	$8, %r13		# ptr_src_prev
	movq	%r15, %rax
	addq	%r12, %rax
	addq	$8, %rax		# ptr_src_row
	movq	%r14, %rdx
	addq	%r12, %rdx
	addq	$8, %rdx		# ptr_dst_row

	movl	$0, %ecx
.Lir2:
	cmpl	%ebx, %ecx
	jge	.Lir2done

	movl	$0, %esi
.Liv2:
	cmpl	%ebx, %esi
	jge	.Lis2
	movl	%esi, %edx
	addl	$4, %edx
	cmpl	%ebx, %edx
	jl	.Liv2
	movl	%esi, %edx
	sall	$3, %edx
	movsd	(%rax, %rdx), %xmm0
	movsd	-8(%rax, %rdx), %xmm1
	movsd	8(%rax, %rdx), %xmm2
	movsd	(%r13, %rdx), %xmm3
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	movsd	(%r12, %rdx), %xmm3
	addsd	%xmm3, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	%xmm0, (%rdx, %rdx)
	incl	%esi
	jmp	.Liv2
.Lis2:
	movl	%esi, %edx
	sall	$3, %edx
	cmpl	$4, %esi
	cmpl	%ebx, %esi
	jle	.Liv2
	movl	%esi, %edx
	sall	$3, %edx
	vmovups	(%rax, %rdx), %ymm0
	vmovups	-8(%rax, %rdx), %ymm1
	vmovups	8(%rax, %rdx), %ymm2
	vmovups	(%r13, %rdx), %ymm3
	vmovups	(%r12, %rdx), %ymm4
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovups	%ymm0, (%rdx, %rdx)
	movl	$4, %esi
	addl	%esi, %esi
	cmpl	%ebx, %esi
	jle	.Liv2
	jmp	.Liv2

.Lir2done:
	addq	$1, %r13
	jmp	.Ltime

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d
