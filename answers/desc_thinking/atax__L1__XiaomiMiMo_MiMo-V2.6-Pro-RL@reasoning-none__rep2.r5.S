	.file	"atax.S"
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

	# ---- zero y[0 .. n-1] ----
	movq	%rsi, %rbx
.zero_loop:
	decq	%rbx
	js	.zero_done
	movq	$0, (%r8, %rbx, 8)
	jmp	.zero_loop
.zero_done:

	xorl	%r11d, %r11d

.row_loop:
	cmpq	%rdi, %r11
	jge	.done

	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12   # r12 = &A[i][0]

	# --- Pass 1: tmp[i] = sum_j A[i][j]*x[j] ---
	pxor	%xmm3, %xmm3            # scalar tail accumulator
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1

	movq	%rsi, %rbx              # remaining count
	movq	%rcx, %r10              # r10 = x cursor

.vec8:
	cmpq	$8, %rbx
	jb	.vec_done
	vmovupd	(%r12), %ymm2
	vmulpd	(%r10), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r12), %ymm2
	vmulpd	32(%r10), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$64, %r12
	addq	$64, %r10
	subq	$8, %rbx
	jmp	.vec8

.vec_done:
.scalar1:
	testq	%rbx, %rbx
	jz	.reduce
	vmovsd	(%r12), %xmm2
	vmulsd	(%r10), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	addq	$8, %r12
	addq	$8, %r10
	decq	%rbx
	jnz	.scalar1

.reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0

	leaq	(%r9, %r11, 8), %r14
	vmovsd	%xmm0, (%r14)

	# --- Pass 2: y[j] += A[i][j] * tmp[i] ---
	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12

	vbroadcastsd	(%r14), %ymm2

	movq	%rsi, %rbx
	movq	%r8, %r10

.upd8:
	cmpq	$8, %rbx
	jb	.upd1
	vmovupd	(%r12), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r10), %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	vmovupd	32(%r12), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	32(%r10), %ymm0, %ymm0
	vmovupd	%ymm0, 32(%r10)
	addq	$64, %r12
	addq	$64, %r10
	subq	$8, %rbx
	jmp	.upd8

.upd1:
	testq	%rbx, %rbx
	jz	.next_row
	vmovsd	(%r12), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%r10), %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	addq	$8, %r12
	addq	$8, %r10
	decq	%rbx
	jnz	.upd1

.next_row:
	incq	%r11
	jmp	.row_loop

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
