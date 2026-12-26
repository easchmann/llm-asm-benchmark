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

	// Save args into callee-saved regs
	movq	%rdi, %rbx		// rbx = ni
	movq	%rsi, %r13		// r13 = nj
	movq	%rdx, %r14		// r14 = nk
	movq	%rcx, %r15		// r15 = nl

	// r8 = tmp, r9 = A already
	movq	16(%rbp), %r10		// r10 = B
	// C at 24(%rbp), D at 32(%rbp) (loaded in phase 2)

	vbroadcastsd	%xmm0, %ymm15	// alpha
	vbroadcastsd	%xmm1, %ymm14	// beta

	// ================= PHASE 1 =================
	xorq	%r12, %r12		// i = 0
.Lp1_i:
	cmpq	%rbx, %r12
	jge	.Lp1_done

	// rcx = A + i*nk*8
	movq	%r12, %rax
	imulq	%r14, %rax
	leaq	(%r9, %rax, 8), %rcx

	// r11 = tmp + i*nj*8
	movq	%r12, %rax
	imulq	%r13, %rax
	leaq	(%r8, %rax, 8), %r11

	// vectorized j
	xorq	%rdi, %rdi		// j = 0
.Lp1_jv:
	// if (j + 4 > nj) break
	movq	%rdi, %rax
	addq	$4, %rax
	cmpq	%r13, %rax
	jg	.Lp1_jv_done

	vpxor	%ymm0, %ymm0, %ymm0	// acc = 0

	xorq	%rsi, %rsi		// k = 0
	// rdx = B + k*nj*8 + j*8   -> initialize to B + j*8 and step by nj*8
	leaq	(%r10, %rdi, 8), %rdx	// Bptr = B + j*8
.Lp1_k:
	cmpq	%r14, %rsi
	jge	.Lp1_k_done

	// load alpha*A[i][k] into ymm1
	vmovddup  (%rcx,%rsi,8), %ymm1   // hmm, vmovddup with ymm load duplicates a 64-bit value from memory? 
