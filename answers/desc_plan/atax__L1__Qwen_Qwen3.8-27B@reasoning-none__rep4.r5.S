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
	movq	%r9,  %r11		# r11 = tmp (caller-saved, but we keep it in r11)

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
	# rbx still points to start of y. Good.

	# Outer loop: i = 0 to m-1
	movq	$0, %rax			# rax = i

.Louter_check:
	cmpq	%r12, %rax
	je	.Louter_end

	# Compute row pointer: row = A + i * n * 8
	movq	%rax, %r10
	imulq	%r13, %r10
	shlq	$3, %r10
	addq	%r14, %r10			# r10 = row pointer

	# ---- Step 2a: Compute tmp[i] ----
	vxorpd	%xmm0, %xmm0, %xmm0		# acc0
	vxorpd	%xmm1, %xmm1, %xmm1		# acc1
	vxorpd	%xmm2, %xmm2, %xmm2		# acc2
	vxorpd	%xmm3, %xmm3, %xmm3		# acc3

	movq	%r10, %rdx			# rdx = A row pointer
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
	movq	%xmm4, %r9
	shrq	$64, %r9
	vmovq	%r9, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1		# acc1 += p1

	vaddsd	%xmm6, %xmm2, %xmm2		# acc2 += p2

	# Extract p3 (high 64 bits of xmm6)
	movq	%xmm6, %r9
	shrq	$64, %r9
	vmovq	%r9, %xmm7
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
	addq	%r11, %r11		# This is wrong, r11 is tmp base, we need to add offset
	# Let me redo: 
	# tmp + i*8
	movq	%rax, %r11
	shlq	$3, %r11
	# Wait, r11 was tmp base. I overwrote it.
	# Let me use a different register for tmp base.
	# I'll use r12 for m, r13 for n, r14 for A, r15 for x, rbx for y.
	# I used r11 for tmp base earlier. Let's stick to that and not overwrite it.
	# In the row pointer calc, I used r10.
	# So r11 is free to hold tmp base.
	# Let me re-assign:
	# r12 = m, r13 = n, r14 = A, r15 = x, rbx = y, r11 = tmp.
	# In row pointer: used r10.
	# In dot product: used rdx (A row), r8 (x), rcx (count), ymm0-3 (acc), ymm4-7 (temp), xmm0-7 (acc/temp), r9 (temp).
	# So r11 is free. I should have kept tmp base in r11.
	# But I moved tmp base to r11 at the start? No, I moved it to r11 in the save section: "movq %r9, %r11".
	# So r11 holds tmp base.
	# But then I used r11 for row pointer? No, I used r10 for row pointer.
	# So r11 should still hold tmp base.
	# Let's check: "movq %r9, %r11" at the start. Yes.
	# Then I did not modify r11 until now.
	# So:
	leaq	(, %rax, 8), %r9		# r9 = i*8
	addq	%r11, %r9			# r9 = tmp + i*8
	vmovsd	%xmm0, (%r9)

	# ---- Step 2b: Update y ----
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = tmp[i] broadcast

	# Reset pointers for y update
	movq	%r10, %rdx			# rdx = row pointer (still valid? Yes, r10 was not modified)
	# Wait, r10 was the row pointer. I used it in dot product. It should still be valid.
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
