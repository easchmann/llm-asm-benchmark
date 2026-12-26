	.file	"atax.c"
	.text
	.globl	atax
	.type	atax, @function
atax:
	.cfi_startproc
	endbr64

	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset 3, -16
	pushq	%r12
	.cfi_def_cfa_offset 24
	.cfi_offset 12, -24
	pushq	%r13
	.cfi_def_cfa_offset 32
	.cfi_offset 13, -32
	pushq	%r14
	.cfi_def_cfa_offset 40
	.cfi_offset 14, -40

	# System V ABI: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	testq	%rdi, %rdi
	jle	.done
	testq	%rsi, %rsi
	jle	.done

	# 1. Initialize y[0..n-1] to 0.0
	movq	%rsi, %rax
	movq	%r8, %r10
	vpxor	%xmm0, %xmm0, %xmm0

.zero_vec:
	cmpq	$4, %rax
	jl	.zero_scalar
	vmovupd	%xmm0, (%r10)
	vmovupd	%xmm0, 16(%r10)
	addq	$32, %r10
	subq	$4, %rax
	jmp	.zero_vec

.zero_scalar:
	testq	%rax, %rax
	jz	.zero_done
.vscalar_loop:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rax
	jnz	.vscalar_loop
.zero_done:

	# 2. Main loop over rows i = 0 to m-1
	xorq	%r11, %r11

.row_loop:
	# Pointer to A[i][0]: A + i * n * 8
	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12

	# Pointer to x[0]
	movq	%rcx, %r13

	# Pointer to tmp[i]
	leaq	(%r9, %r11, 8), %r14

	# --- Pass 1: Compute tmp[i] = sum_j(A[i][j] * x[j]) ---

	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm1, %xmm1, %xmm1

	movq	%rsi, %rax

.calc8_check:
	cmpq	$8, %rax
	jb	.calc4_check

	vmovupd	(%r12), %ymm2
	vmulpd	(%r13), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	32(%r12), %ymm3
	vmulpd	32(%r13), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$64, %r12
	addq	$64, %r13
	subq	$8, %rax
	jmp	.calc8_check

.calc4_check:
	cmpq	$4, %rax
	jb	.calc_scalar_check

	vmovupd	(%r12), %ymm2
	vmulpd	(%r13), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax

.calc_scalar_check:
	testq	%rax, %rax
	jz	.calc_reduce

.calc_loop:
	vmovsd	(%r12), %xmm2
	vmulsd	(%r13), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.calc_loop

.calc_reduce:
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0

	vextractf128 $1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1

	vaddpd	%xmm1, %xmm0, %xmm0

	vhaddpd	%xmm0, %xmm0, %xmm0

	vmovsd	%xmm0, (%r14)

	# --- Pass 2: Update y[j] = y[j] + A[i][j] * tmp[i] ---

	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12

	movq	%r8, %r13

	vbroadcastsd	(%r14), %ymm2

	movq	%rsi, %rax

.upd8_check:
	cmpq	$8, %rax
	jb	.upd4_check

	vmovupd	(%r12), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r13), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13)

	vmovupd	32(%r12), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	32(%r13), %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r13)

	addq	$64, %r12
	addq	$64, %r13
	subq	$8, %rax
	jmp	.upd8_check

.upd4_check:
	cmpq	$4, %rax
	jb	.upd_scalar_check

	vmovupd	(%r12), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r13), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13)

	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax

.upd_scalar_check:
	testq	%rax, %rax
	jz	.next_row

.upd_loop:
	vmovsd	(%r12), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%r13), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)

	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.upd_loop

.next_row:
	incq	%r11
	cmpq	%rdi, %r11
	jl	.row_loop

.done:
	popq	%r14
	.cfi_def_cfa_offset 32
	.cfi_restore 14
	popq	%r13
	.cfi_def_cfa_offset 24
	.cfi_restore 13
	popq	%r12
	.cfi_def_cfa_offset 16
	.cfi_restore 12
	popq	%rbx
	.cfi_def_cfa_offset 8
	.cfi_restore 3
	ret
	.cfi_endproc
.size	atax, .-atax
