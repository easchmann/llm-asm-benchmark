	.text
	.globl gemm
	.type gemm, @function
gemm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	// Symmetrize: force beta >= 0 by flipping sign of A
	// store alpha and beta on stack
	vmovsd	%xmm0, -8(%rbp)      // alpha
	vmovsd	%xmm1, -16(%rbp)     // beta
	movq	%rdi, -24(%rbp)      // ni
	movq	%rsi, -32(%rbp)      // nj
	movq	%rdx, -40(%rbp)      // nk
	movq	%rcx, -48(%rbp)      // C
	movq	%r8,  -56(%rbp)      // A
	movq	%r9,  -64(%rbp)      // B

	// if beta < 0, negate alpha and beta, negate A
	vxorpd	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm1         // if beta >= 0, jump
	jae	.Lbeta_ok

	// beta < 0: negate alpha, beta, A
	vxorpd	%xmm6, %xmm6, %xmm6
	vsubsd	%xmm1, %xmm6, %xmm1  // beta = -beta
	vsubsd	%xmm0, %xmm6, %xmm0  // alpha = -alpha
	vmovsd	%xmm0, -8(%rbp)
	vmovsd	%xmm1, -16(%rbp)

	// negate all elements of A
	movq	%r8, %r10           // A ptr
	movq	%rdi, %rax
	imulq	%rdx, %rax          // ni*nk
.Lneg_loop:
	testq	%rax, %rax
	jz	.Lbeta_ok
	vxorpd	%xmm7, %xmm7, %xmm7
	vsubsd	(%r10), %xmm7, %xmm7
	vmovsd	%xmm7, (%r10)
	addq	$8, %r10
	subq	$1, %rax
	jmp	.Lneg_loop

.Lbeta_ok:
	movq	-24(%rbp), %rdi     // ni
	movq	-32(%rbp), %rsi     // nj
	movq	-40(%rbp), %rdx     // nk
	movq	-48(%rbp), %rcx     // C
	movq	-56(%rbp), %r8      // A
	movq	-64(%rbp), %r9      // B

	xorq	%r13, %r13          // i = 0
.Li_loop:
	cmpq	%rdi, %r13
	jge	.Ldone

	xorq	%r14, %r14          // j = 0
.Lj_loop:
	cmpq	%rsi, %r14
	jge	.Lj_done

	// B_col = B + j*8  (column stride = nj*8)
	movq	%r9, %rbx
	leaq	(%r9, %r14, 8), %rbx   // &B[0][j]

	// A_row = A + i*nk*8
	movq	%r13, %rax
	imulq	%rdx, %rax
	leaq	(%r8, %rax, 8), %r15   // &A[i][0]

	// C_ptr = C + (i*nj + j)*8
	movq	%r13, %rax
	imulq	%rsi, %rax
	addq	%r14, %rax
	leaq	(%rcx, %rax, 8), %r12 // &C[i][j]

	// acc0 = acc1 = acc2 = acc3 = 0
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

	movq	%rdx, %r10          // k counter
.Lk_loop:
	cmpq	$8, %r10
	jl	.Lk_scalar

	// load 4 A values into ymm4, ymm5
	vmovupd	(%r15), %ymm4
	vmovupd	32(%r15), %ymm5

	// load 4 B values (column, stride nj*8)
	// B[k][j], B[k+1][j], B[k+2][j], B[k+3][j]
	movq	%rsi, %rax
	leaq	(%rbx), %r11         // &B[k][j]
	vbroadcastsd	(%r11), %ymm6
	vbroadcastsd	(%r11, %rax, 8), %ymm7
	vfmadd231pd	%ymm4, %ymm6, %ymm0
	vfmadd231pd	%ymm5, %ymm7, %ymm1

	leaq	(%r11, %rax, 2), %r11   // &B[k+2][j]  (2*rsi)
	vbroadcastsd	(%r11), %ymm6
	vbroadcastsd	(%r11, %rax, 8), %ymm7
	vfmadd231pd	%ymm4, %ymm6, %ymm2
	vfmadd231pd	%ymm5, %ymm7, %ymm3

	// advance
	addq	$64, %r15
	// advance rbx by 4 * nj * 8 = 32*nj
	movq	%rsi, %rax
	shlq	$5, %rax
	addq	%rax, %rbx
	subq	$8, %r10
	jmp	.Lk_loop

.Lk_scalar:
	testq	%r10, %r10
	jz	.Lk_done

	vmovsd	(%r15), %xmm4        // A[i][k]
	vbroadcastsd	(%rbx), %ymm6   // B[k][j]
	vfmadd231pd	%ymm4, %ymm6, %ymm0

	addq	$8, %r15
	movq	%rsi, %rax
	leaq	(%rbx, %rax, 8), %rbx
	subq	$1, %r10
	jmp	.Lk_scalar

.Lk_done:
	// reduce ymm0 + ymm1 + ymm2 + ymm3
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	// horizontal reduce ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpcklpd	%xmm0, %xmm0, %xmm1
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm0   // sum

	// C[i][j] = alpha * sum + beta * C[i][j]
	vmovsd	-8(%rbp), %xmm8    // alpha
	vmovsd	-16(%rbp), %xmm9   // beta

	// if beta == 0, skip old C multiply
	vxorpd	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm9
	jbe	.Lbeta_le_zero
	// beta > 0: C = alpha * sum + beta * C_old
	vmulsd	(%r12), %xmm9, %xmm7
	vfmadd132sd	%xmm8, %xmm7, %xmm0   // xmm0 = alpha*sum + old
	vmovsd	%xmm0, (%r12)
	jmp	.Lnext_j

.Lbeta_le_zero:
	// beta <= 0: since we symmetrized, beta == 0
	// C = alpha * sum (beta==0, already negated A if needed)
	vmulsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12)

.Lnext_j:
	addq	$1, %r14
	jmp	.Lj_loop

.Lj_done:
	addq	$1, %r13
	jmp	.Li_loop

.Ldone:
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size gemm, .-gemm
