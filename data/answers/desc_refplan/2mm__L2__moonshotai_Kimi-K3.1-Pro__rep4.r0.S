	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* Save callee-saved registers. */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack arguments: B, C, and D. */
	movq	56(%rsp), %r10
	movq	64(%rsp), %r11
	movq	72(%rsp), %r12

	/* ymm3 = beta in all four lanes. */
	vbroadcastsd	%xmm1, %ymm3

	/*
	 * Phase 1: tmp = alpha * A * B.
	 *
	 * rdi = ni, rsi = nj, rdx = nk
	 * r8  = tmp, r10 = B
	 * r13 = current tmp row, r14 = current A row
	 * r9  = nj rounded down to a multiple of four
	 */
	xorl	%ebx, %ebx
	movq	%r8, %r13
	movq	%r9, %r14
	movq	%rsi, %r9
	andq	$-4, %r9

.Lphase1_row:
	/* Clear the current tmp row. */
	xorl	%eax, %eax
	vxorpd	%ymm4, %ymm4, %ymm4

.Lphase1_zero_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_zero_scalar
	vmovups	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_zero_vector

.Lphase1_zero_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_zero_done
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_zero_scalar

.Lphase1_zero_done:
	/* rbp = k, r15 = row k of B. */
	xorl	%ebp, %ebp
	movq	%r10, %r15

.Lphase1_k_test:
	cmpq	%rdx, %rbp
	jge	.Lphase1_row_done

	/* ymm2 = broadcast(alpha * A[i][k]). */
	vmulsd	(%r14,%rbp,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax

.Lphase1_j_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_j_scalar
	vmovups	(%r13,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovups	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_j_vector

.Lphase1_j_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_k_done
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%r15,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_j_scalar

.Lphase1_k_done:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15
	jmp	.Lphase1_k_test

.Lphase1_row_done:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13
	leaq	(%r14,%rdx,8), %r14
	cmpq	%rdi, %rbx
	jl	.Lphase1_row

	/*
	 * Phase 2: D = beta * D + tmp * C.
	 *
	 * rcx = nl, r11 = C, r12 = D
	 * r13 = current tmp row, r14 = current D row
	 * r9  = nl rounded down to a multiple of four
	 */
	xorl	%ebx, %ebx
	movq	%r8, %r13
	movq	%r12, %r14
	movq	%rcx, %r9
	andq	$-4, %r9

.Lphase2_row:
	/* Scale the current D row by beta. */
	xorl	%eax, %eax

.Lphase2_scale_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_scale_scalar
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovups	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_scale_vector

.Lphase2_scale_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_scale_done
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_scale_scalar

.Lphase2_scale_done:
	/* rbp = j, r15 = row j of C. */
	xorl	%ebp, %ebp
	movq	%r11, %r15

.Lphase2_j_test:
	cmpq	%rsi, %rbp
	jge	.Lphase2_row_done

	/* ymm2 = broadcast(tmp[i][j]). */
	vbroadcastsd	(%r13,%rbp,8), %ymm2
	xorl	%eax, %eax

.Lphase2_l_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_l_scalar
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovups	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_l_vector

.Lphase2_l_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_j_done
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	(%r15,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_l_scalar

.Lphase2_j_done:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15
	jmp	.Lphase2_j_test

.Lphase2_row_done:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13
	leaq	(%r14,%rcx,8), %r14
	cmpq	%rdi, %rbx
	jl	.Lphase2_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
