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

	# rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp

	testq	%rdi, %rdi
	jle	.done
	testq	%rsi, %rsi
	jle	.done

	# ---- zero y[0 .. n-1] ----
	vpxor	%xmm0, %xmm0, %xmm0
	movq	%r8, %r10
	movq	%rsi, %rax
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
.zero_tail:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rax
	jnz	.zero_tail
.zero_done:

	xorq	%r11, %r11

.row_loop:
	# r12 = &A[i][0]
	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12

	movq	%rcx, %r13            # r13 = &x[0]
	leaq	(%r9, %r11, 8), %r14  # r14 = &tmp[i]

	# --- Pass 1: tmp[i] = sum_j A[i][j]*x[j] ---
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1
	movq	%rsi, %rax

.calc8:
	cmpq	$8, %rax
	jb	.calc4
	vmovupd	(%r12), %ymm2
	vmulpd	(%r13), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r12), %ymm3
	vmulpd	32(%r13), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %r12
	addq	$64, %r13
	subq	$8, %rax
	jmp	.calc8

.calc4:
	cmpq	$4, %rax
	jb	.calc1
	vmovupd	(%r12), %ymm2
	vmulpd	(%r13), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax

.calc1:
	testq	%rax, %rax
	jz	.calc_reduce
.calc_tail:
	vmovsd	(%r12), %xmm2
	vmulsd	(%r13), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.calc_tail

.calc_reduce:
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm3, %ymm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)

	# --- Pass 2: y[j] += A[i][j] * tmp[i] ---
	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12
	movq	%r8, %r13

	vbroadcastsd	(%r14), %ymm2

	movq	%rsi, %rax

.upd8:
	cmpq	$8, %rax
	jb	.upd4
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
	jmp	.upd8

.upd4:
	cmpq	$4, %rax
	jb	.upd1
	vmovupd	(%r12), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r13), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13)
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax

.upd1:
	testq	%rax, %rax
	jz	.next_row
.upd_tail:
	vmovsd	(%r12), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%r13), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)
	addq	$8, %r12
	addq	$8, %r13
	decq	%rax
	jnz	.upd_tail

.next_row:
	incq	%r11
	cmpq	%rdi, %r11
	jl	.row_loop

.done:
	vzeroupper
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
