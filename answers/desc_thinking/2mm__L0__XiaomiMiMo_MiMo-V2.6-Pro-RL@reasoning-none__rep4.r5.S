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
	subq	$64, %rsp			// Allocate stack space for structures/SP

	// Save stack pointer to retrieve args
	movq	%rsp, %rax			
	
	// Save arguments
	movq	%rdi, %rbx			// ni
	movq	%rsi, %r12			// nj
	movq	%rdx, %r13			// nk
	movq	%rcx, %r14			// nl
	movq	%r8, %r15			// tmp
	movq	%r9, %rax			// A
	movq	%rax, -56(%rbp)		// save A

	// Compute constants
	// alpha broadcast
	vbroadcastsd	%xmm0, %ymm15		
	// B stride = nj * 8
	movq	%r12, %rcx
	shlq	$3, %rcx
	movq	%rcx, -32(%rbp)		

	// Save B, C, D pointers from stack
	movq	16(%rbp), %r8			// B
	movq	24(%rbp), %r9			// C
	movq	32(%rbp), %r10			// D
	
	// ------------------ PHASE 1 ------------------
	// Computes tmp = alpha * A * B
	
	xorq	%rdi, %rdi			// i = 0
.Lp1_i:
	cmpq	%rbx, %rdi
	jge	.Lp1_done

	// Precompute A[i][0]
	movq	-56(%rbp), %rax
	imulq	%r13, %rdi			// i * nk
	leaq	(%rax, %rdi, 8), %rax
	movq	%rax, -40(%rbp)		// A_i
	
	// Precompute tmp[i][0]
	movq	%rdi, %rdx
	imulq	%r12, %rdx
	leaq	(%r15, %rdx, 8), %rdx
	movq	%rdx, -48(%rbp)		// tmp_i
	
	xorq	%rsi, %rsi			// j = 0
.Lp1_jv:
	leaq	4(%rsi), %rax
	cmpq	%r12, %rax
	jg	.Lp1_jv_done

	movq	%rsi, -64(%rbp)		// save j
	
	// acc = 0
	vxorpd	%ymm0, %ymm0, %ymm0		
	
	leaq	(%r8, %rsi, 8), %rcx		// B_ptr = &B[0][j]
	xorq	%rax, %rax			// k = 0
.Lp1_kv:
	cmpq	%r13, %rax
	jge	.Lp1_kv_done

	// Load A[i][k] and multiply by alpha
	movq	-40(%rbp), %rdx
	vbroadcastsd	(%rdx, %rax, 8), %ymm1
	vmulpd	%ymm1, %ymm15, %ymm2		// alpha * A[i][k]
	
	// Multiply by B[k][j..j+3] and add
	vmulpd	(%rcx), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	
	addq	-32(%rbp), %rcx			// B_ptr += stride
	incq	%rax
	jmp	.Lp1_kv

.Lp1_kv_done:
	movq	-48(%rbp), %rdx
	movq	-64(%rbp), %rsi
	vmovupd	%ymm0, (%rdx, %rsi, 8)
	addq	$4, %rsi
	jmp	.Lp1_jv

.Lp1_jv_done:
	// Scalar tail for j
.Lp1_js:
	cmpq	%r12, %rsi
	jge	.Lp1_i_next

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rsi, -64(%rbp)
	leaq	(%r8, %rsi, 8), %rcx
	xorq	%rax, %rax
.Lp1_ks:
	cmpq	%r13, %rax
	jge	.Lp1_ks_done
	
	movq	-40(%rbp), %rdx
	vbroadcastsd	(%rdx, %rax, 8), %xmm1
	vmulpd	%xmm1, %xmm15, %xmm2
	vmulsd	(%rcx), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	
	addq	-32(%rbp), %rcx
	incq	%rax
	jmp	.Lp1_ks

.Lp1_ks_done:
	movq	-48(%rbp), %rdx
	movq	-64(%rbp), %rsi
	vmovsd	%xmm0, (%rdx, %rsi, 8)
	incq	%rsi
	jmp	.Lp1_js

.Lp1_i_next:
	incq	%rdi
	jmp	.Lp1_i

.Lp1_done:
	vzeroupper
	
	// ------------------ PHASE 2 ------------------
	// Computes D = beta * D + tmp * C
	
	vmovsd	%xmm1, -24(%rbp)		// Save beta
	movq	24(%rbp), %r9			// C
	movq	32(%rbp), %r10			// D
	xorq	%rdi, %rdi			// i = 0

.Lp2_i:
	cmpq	%rbx, %rdi
	jge	.Lp2_done
	
	movq	%rdi, %rax
	imulq	%r12, %rax
	leaq	(%r15, %rax, 8), %r11		// tmp_i
	
	movq	%rdi, %rax
	imulq	%r14, %rax
	leaq	(%r10, %rax, 8), %r15		// D_i
	
	xorq	%rsi, %rsi			// j = 0
.Lp2_j:
	cmpq	%rsi, %r14
	jle	.Lp2_i_next

	vmovsd	-24(%rbp), %xmm3
	vmulsd	(%r15, %rsi, 8), %xmm3, %xmm0
	
	movq	%rsi, -64(%rbp)
	leaq	(%r9, %rsi, 8), %rcx		// C_ptr = &C[0][j]
	
	shlq	$3, %r14			// C stride = nl * 8
	
	xorq	%rax, %rax			// k = 0
.Lp2_k:
	cmpq	%r12, %rax
	jge	.Lp2_k_done
	
	vmovsd	(%r11, %rax, 8), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	
	addq	%r14, %rcx
	incq	%rax
	jmp	.Lp2_k

.Lp2_k_done:
	movq	-64(%rbp), %rsi
	vmovsd	%xmm0, (%r15, %rsi, 8)
	shrq	$3, %r14			// Restore nl
	incq	%rsi
	jmp	.Lp2_j

.Lp2_i_next:
	incq	%rdi
	jmp	.Lp2_i

.Lp2_done:
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack,"",@progbits
