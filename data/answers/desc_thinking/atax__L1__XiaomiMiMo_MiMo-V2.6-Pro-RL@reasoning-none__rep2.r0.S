	.file	"atax.c"
	.text
	.globl	atax
	.type	atax, @function
atax:
	.cfi_startproc
	endbr64
	
	# System V ABI: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	# We need to save caller-saved registers we intend to preserve or reuse.
	# Since this is a leaf function and we can use caller-saved regs, 
	# we just need to be careful not to clobber arguments we need later.
	# We need m, n, A, x, y, tmp. That's 6 registers (rdi, rsi, rdx, rcx, r8, r9).
	# This covers all general purpose registers we have easily.
	# Let's map them:
	# rdi: m
	# rsi: n
	# rdx: A
	# rcx: x
	# r8:  y
	# r9:  tmp
	
	testq	%rdi, %rdi
	jle	.done
	testq	%rsi, %rsi
	jle	.done

	# 1. Initialize y[0..n-1] to 0.0
	# Use %rax as loop counter for n.
	movq	%rsi, %rax
	movq	%r8, %r10         # r10 = &y[0]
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
	# We use %r11 as row counter i.
	xorq	%r11, %r11

.row_loop:
	# Calculate Pointer to A[i][0]: A + i * n * 8
	movq	%r11, %rax
	imulq	%rsi, %rax       # rax = i * n
	leaq	(%rdx, %rax, 8), %r12  # r12 = &A[i][0]
	
	# Calculate Pointer to x[0]: r13 = x
	movq	%rcx, %r13
	
	# Calculate Pointer to tmp[i]: r14 = tmp + i * 8
	leaq	(%r9, %r11, 8), %r14

	# --- Pass 1: Compute tmp[i] = sum_j(A[i][j] * x[j]) ---
	
	# Use accumulators ymm0, ymm1.
	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm1, %xmm1, %xmm1
	
	movq	%rsi, %rax       # current n
	
	# Vectorized Loop (8 elements at a time using 2x ymm)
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

	# Vectorized Loop (4 elements at a time using 1x ymm)
.calc4_check:
	cmpq	$4, %rax
	jb	.calc_scalar_check
	
	vmovupd	(%r12), %ymm2
	vmulpd	(%r13), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %rax

	# Scalar Loop (remaining 1-3)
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

	# Reduce accumulators to a single value in xmm0
.calc_reduce:
	# Combine ymm1 into ymm0
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0  # Lower xmm0 has sum of 4 core + sum of 4 core
	
	vextractf128 $1, %ymm1, %xmm3
	vaddpd	%xmm3, %ymm1, %ymm1  # Lower xmm1 has sum of 4 core
	
	vaddpd	%xmm1, %xmm0, %xmm0  # Combine all
	
	# Horizontal sum of xmm0 (2 doubles) + scalar accumulator
	vhaddpd	%xmm0, %xmm0, %xmm0  # xmm0[0] = sum of all
	
	# Store tmp[i]
	vmovsd	%xmm0, (%r14)
	
	# --- Pass 2: Update y[j] = y[j] + A[i][j] * tmp[i] ---
	
	# Reload A row pointer and y pointer.
	# r12 currently points to end of A row. Recalculate or reset?
	# We can just use the original calculation again.
	# Actually, we only need A row pointer. 
	# Let's use r15 as row pointer again? No, recalculate A ptr.
	
	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%rdx, %rax, 8), %r12  # r12 = &A[i][0]
	
	movq	%r8, %r13            # r13 = &y[0]
	
	# Load scalar tmp[i] broadcasted to ymm2
	vbroadcastsd	(%r14), %ymm2
	
	movq	%rsi, %rax           # current n
	
	# Vectorized (8 loop)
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

	# Vectorized (4 loop)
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

	# Scalar loop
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
	ret
	.cfi_endproc
.size	atax, .-atax
