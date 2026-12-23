	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# r (7th argument) is at 8(%rsp) at function entry.

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Now rsp = entry_rsp - 40. The 7th arg is at rsp + 48.

	movq	48(%rsp), %r15          # r15 = r base

	# Zero out s[0..m-1]
	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rcx, %r13
	movq	%rdi, %r11
.Lzero_s:
	cmpq	$4, %r11
	jl	.Lzero_s_tail
	vmovupd	%ymm0, (%r13)
	addq	$32, %r13
	addq	$-4, %r11
	jmp	.Lzero_s
.Lzero_s_tail:
	testq	%r11, %r11
	jz	.Lzero_s_done
	vmovsd	%xmm0, (%r13)
	addq	$8, %r13
	decq	%r11
	jmp	.Lzero_s_tail
.Lzero_s_done:

	# Zero out q[0..n-1]
	movq	%r8, %r13
	movq	%rsi, %r11
.Lzero_q:
	cmpq	$4, %r11
	jl	.Lzero_q_tail
	vmovupd	%ymm0, (%r13)
	addq	$32, %r13
	addq	$-4, %r11
	jmp	.Lzero_q
.Lzero_q_tail:
	testq	%r11, %r11
	jz	.Lzero_q_done
	vmovsd	%xmm0, (%r13)
	addq	$8, %r13
	decq	%r11
	jmp	.Lzero_q_tail
.Lzero_q_done:

	# Main loop over rows i = 0 .. n-1
	xorq	%r12, %r12              # r12 = i
.Lrow:
	cmpq	%rsi, %r12
	jge	.Ldone

	# &A[i][0] = A + (i * m) * 8
	movq	%r12, %r11
	imulq	%rdi, %r11
	leaq	(%rdx, %r11, 8), %r14   # r14 = &A[i][0]

	# r[i] broadcast to all four double-lanes of ymm3
	vmovsd	(%r15, %r12, 8), %xmm3
	vbroadcastsd %xmm3, %ymm3

	# Column index j = 0
	xorq	%rbx, %rbx

	vpxor	%ymm4, %ymm4, %ymm4           # vector accumulator for q[i]
	vpxor	%xmm5, %xmm5, %xmm5           # scalar accumulator for tail

	# Inner loop over columns, 4 at a time
.Lcol4:
	movq	%rdi, %r11
	subq	%rbx, %r11
	cmpq	$4, %r11
	jl	.Lcol1

	vmovupd	(%r14, %rbx, 8), %ymm1   # A[i][j..j+3]
	vmovupd	(%r9,  %rbx, 8), %ymm2   # p[j..j+3]
	vmovupd	(%rcx, %rbx, 8), %ymm0   # s[j..j+3]

	# s[j..j+3] += A[i][j..j+3] * r[i]
	vfmadd231pd %ymm3, %ymm1, %ymm0
	vmovupd	%ymm0, (%rcx, %rbx, 8)

	# acc += A[i][j..j+3] * p[j..j+3]
	vfmadd231pd %ymm2, %ymm1, %ymm4

	addq	$4, %rbx
	jmp	.Lcol4

	# Scalar tail
.Lcol1:
	cmpq	%rdi, %rbx
	jge	.Lrow_done

	vmovsd	(%r14, %rbx, 8), %xmm1
	vmovsd	(%r9,  %rbx, 8), %xmm2
	vmovsd	(%rcx, %rbx, 8), %xmm0

	# s[j] += A[i][j] * r[i]
	vfmadd231sd %xmm3, %xmm1, %xmm0
	vmovsd	%xmm0, (%rcx, %rbx, 8)

	# scalar_acc += A[i][j] * p[j]  (kept separate from ymm4)
	vfmadd231sd %xmm2, %xmm1, %xmm5

	incq	%rbx
	jmp	.Lcol1

.Lrow_done:
	# Horizontal reduction of ymm4
	vextractf128 $1, %ymm4, %xmm6
	vaddpd	%xmm6, %xmm4, %xmm4       # xmm4 = [a0+a2, a1+a3, 0, 0]
	vhaddpd	%xmm4, %xmm4, %xmm4       # xmm4[0] = total vector sum
	vaddsd	%xmm5, %xmm4, %xmm4       # add scalar tail contribution
	vmovsd	%xmm4, (%r8, %r12, 8)     # q[i] = ...

	incq	%r12
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

