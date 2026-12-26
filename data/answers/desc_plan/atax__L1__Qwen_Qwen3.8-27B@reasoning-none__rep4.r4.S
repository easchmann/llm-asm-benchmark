	.text
	.globl atax
	.type atax, @function
	.code64

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 calling convention:
#   rdi  - m
#   rsi  - n
#   rdx  - A
#   rcx  - x
#   r8   - y
#   r9   - tmp

atax:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments to dedicated registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,  %rbx		# rbx = y
	movq	%r9,  %r10		# r10 = tmp (caller-saved, but we keep it in r10)

	# Zero y[0..n-1]
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = 0

	# Vectorized zeroing
	movq	%r13, %rax
	shrq	$2, %rax
	movq	%rbx, %rdi			# rdi = current y pointer

.Lzero_y_main:
	cmpq	$0, %rax
	je	.Lzero_y_tail
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rax
	jne	.Lzero_y_main

.Lzero_y_tail:
	movq	%r13, %rax
	andq	$3, %rax
	jz	.Lzero_y_done

.Lzero_y_tail_loop:
	testq	%rax, %rax
	jz	.Lzero_y_done
	vmovq	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jne	.Lzero_y_tail_loop

.Lzero_y_done:
	# Reset rbx to original y pointer for later use
	# Actually, we used rdi as the moving pointer. We need rbx to point to start of y.
	# We saved rbx at start, but we overwrote rdi which was a copy.
	# We need rbx to be the base pointer for y for the update loops.
	# The previous code used rbx as the base. Let's make sure rbx still points to y.
	# In the zeroing step, we used rdi. So rbx is untouched and still points to y. Good.

	# Outer loop: i = 0 to m-1
	movq	$0, %rax			# rax = i

.Louter_check:
	cmpq	%r12, %rax
	je	.Louter_end

	# Compute row pointer: row = A + i * n * 8
	movq	%rax, %r11
	imulq	%r13, %r11
	shlq	$3, %r11
	addq	%r14, %r11			# r11 = row pointer

	# ---- Step 2a: Compute tmp[i] ----
	vxorpd	%xmm0, %xmm0, %xmm0		# acc0
	vxorpd	%xmm1, %xmm1, %xmm1		# acc1
	vxorpd	%xmm2, %xmm2, %xmm2		# acc2
	vxorpd	%xmm3, %xmm3, %xmm3		# acc3

	movq	%r11, %rdx			# rdx = A row pointer
	movq	%r15, %r8			# r8 = x pointer

	movq	%r13, %rcx
	shrq	$2, %rcx

.Ldot_main:
	cmpq	$0, %rcx
	je	.Ldot_tail
	vmovupd	(%rdx), %ymm4
	vmovupd	(%r8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4

	vextractf128	$1, %ymm4, %xmm6	# xmm6 = [p2, p3]
	# xmm4 = [p0, p1]

	vaddsd	%xmm4, %xmm0, %xmm0		# acc0 += p0

	# Extract p1 (high 64 bits of xmm4)
	movd	%xmm4, %r9
	shrq	$64, %r9
	movq	%r9, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1		# acc1 += p1

	vaddsd	%xmm6, %xmm2, %xmm2		# acc2 += p2

	# Extract p3 (high 64 bits of xmm6)
	movd	%xmm6, %r9
	shrq	$64, %r9
	movq	%r9, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3		# acc3 += p3

	addq	$32, %rdx
	addq	$32, %r8
	decq	%rcx
	jne	.Ldot_main

.Ldot_tail:
	movq	%r13, %rcx
	andq	$3, %rcx

.Ldot_tail_loop:
	cmpq	$0, %rcx
	je	.Ldot_done
	vmovsd	(%rdx), %xmm4
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jne	.Ldot_tail_loop

.Ldot_done:
	# Reduce
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0

	# Store tmp[i]
	leaq	(, %rax, 8), %r11
	addq	%r10, %r11
	vmovsd	%xmm0, (%r11)

	# ---- Step 2b: Update y ----
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = tmp[i] broadcast

	# Reset pointers for y update
	movq	%r11, %rdx			# rdx = row pointer (recompute or reuse? r11 was overwritten by tmp store)
	# Recompute row pointer
	movq	%rax, %r11
	imulq	%r13, %r11
	shlq	$3, %r11
	addq	%r14, %r11			# r11 = row pointer

	movq	%rbx, %r8			# r8 = y pointer (base)

	movq	%r13, %rcx
	shrq	$2, %rcx

.Ly_update_main:
	cmpq	$0, %rcx
	je	.Ly_update_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8)
	addq	$32, %rdx
	addq	$32, %r8
	decq	%rcx
	jne	.Ly_update_main

.Ly_update_tail:
	movq	%r13, %rcx
	andq	$3, %rcx

.Ly_update_tail_loop:
	cmpq	$0, %rcx
	je	.Ly_update_done
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, (%r8), %xmm1
	vmovsd	%xmm1, (%r8)
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jne	.Ly_update_tail_loop

.Ly_update_done:
	incq	%rax
	jmp	.Louter_check

.Louter_end:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
