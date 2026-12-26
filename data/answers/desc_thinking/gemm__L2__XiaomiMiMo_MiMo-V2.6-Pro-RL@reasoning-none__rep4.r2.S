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
	subq	$24, %rsp		// 5*8=40 + 24 = 64, aligned

	movq	%rdi, %rbx		// ni
	movq	%rsi, %r12		// nj
	movq	%rdx, %r13		// nk
	movq	%rcx, %r14		// C
	movq	%r8,  %r15		// A

	movq	%r9, -48(%rbp)		// B
	vmovsd	%xmm0, -56(%rbp)	// alpha
	vmovsd	%xmm1, -64(%rbp)	// beta

	// B stride (in bytes) for moving between rows = nj * 8
	movq	%r12, %r11
	salq	$3, %r11

	xorq	%rdi, %rdi		// i = 0
.Li:
	vcomisd	%xmm15, %xmm15		// no-op, keep flags clear... actually not needed
	cmpq	%rbx, %rdi
	jge	.Lexit

	// A_row: &A[i][0]
	movq	%rdi, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %rcx

	// C_row: &C[i][0]
	movq	%rdi, %rax
	imulq	%r12, %rax
	leaq	(%r14,%rax,8), %r8

	xorq	%rsi, %rsi		// j = 0

.Lj:
	leaq	4(%rsi), %rax
	cmpq	%r12, %rax
	jg	.Lj_tail

	// === vectorized: 4 j's ===
	vxorpd	%ymm2, %ymm2, %ymm2	// acc = 0

	movq	-48(%rbp), %r10
	leaq	(%r10,%rsi,8), %r10	// &B[0][j]
	movq	%rcx, %rax		// A walker

	xorq	%rdx, %rdx
.Lk_v:
	cmpq	%r13, %rdx
	jge	.Lk_v_done

	vbroadcastsd	(%rax), %ymm3	// A[i][k] broadcast
	vmovupd	(%r10), %ymm4		// B[k][j:j+3]
	vfmadd231pd	%ymm4, %ymm3, %ymm2	// acc += A*B_vec

	addq	$8, %rax
	addq	%r11, %r10
	incq	%rdx
	jmp	.Lk_v

.Lk_v_done:
	// result = alpha*acc + beta*oldC
	vmovupd	(%r8,%rsi,8), %ymm0
	vbroadcastsd	-64(%rbp), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm1	// beta*oldC
	vbroadcastsd	-56(%rbp), %ymm3
	vfmadd231pd	%ymm3, %ymm2, %ymm1	// alpha*acc + beta*oldC
	vmovupd	%ymm1, (%r8,%rsi,8)

	addq	$4, %rsi
	jmp	.Lj

.Lj_tail:
	cmpq	%r12, %rsi
	jge	.Li_done

	// === scalar: 1 j ===
	vxorpd	%xmm2, %xmm2, %xmm2

	movq	-48(%rbp), %r10
	leaq	(%r10,%rsi,8), %r10	// &B[0][j]
	movq	%rcx, %rax

	xorq	%rdx, %rdx
.Lk_s:
	cmpq	%r13, %rdx
	jge	.Lk_s_done

	vmovsd	(%rax), %xmm0
	vmovsd	(%r10), %xmm3
	vfmadd231sd	%xmm3, %xmm0, %xmm2

	addq	$8, %rax
	addq	%r11, %r10
	incq	%rdx
	jmp	.Lk_s

.Lk_s_done:
	vmovsd	(%r8,%rsi,8), %xmm0
	vmovsd	-64(%rbp), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm1
	vmovsd	-56(%rbp), %xmm3
	vfmadd231sd	%xmm3, %xmm2, %xmm1
	vmovsd	%xmm1, (%r8,%rsi,8)

	incq	%rsi
	jmp	.Lj_tail

.Li_done:
	incq	%rdi
	jmp	.Li

.Lexit:
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size gemm, .-gemm
