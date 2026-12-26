	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	mov	8(%rsp), %r10		# r10 = r base (7th arg, on stack)
	push	%rbx
	push	%r12

	# r12 = m rounded down to a multiple of 8 (main-loop bound)
	mov	%rdi, %r12
	and	$-8, %r12

	# ---------------- Phase 1: s[0..m-1] = 0.0 ----------------
	vxorpd	%ymm0, %ymm0, %ymm0	# zero vector (xmm0 doubles as scalar zero)
	xor	%eax, %eax		# j = 0
.Lzs8:
	cmp	%r12, %rax
	jge	.Lzs4
	vmovupd	%ymm0, (%rcx,%rax,8)
	vmovupd	%ymm0, 32(%rcx,%rax,8)
	add	$8, %rax
	jmp	.Lzs8
.Lzs4:
	test	$4, %edi		# one full 4-wide chunk left iff bit 2 of m set
	je	.Lzs1
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
.Lzs1:
	cmp	%rdi, %rax
	jge	.Lzs_done
	vmovsd	%xmm0, (%rcx,%rax,8)	# 0.0
	add	$1, %rax
	jmp	.Lzs1
.Lzs_done:

	# ---------------- Phase 2: outer loop over rows ----------------
	xor	%r11d, %r11d		# i = 0
.Louter:
	# rbx = &A[i][0] = A + 8*(i*m)
	mov	%r11, %rax
	imul	%rdi, %rax		# rax = i*m (64-bit)
	lea	(%rdx,%rax,8), %rbx

	vbroadcastsd (%r10,%r11,8), %ymm0	# ymm0 = r[i] in all lanes

	vxorpd	%ymm4, %ymm4, %ymm4	# q accumulator chain 1
	vxorpd	%ymm5, %ymm5, %ymm5	# q accumulator chain 2

	xor	%eax, %eax		# j = 0

	# ---- 8-wide main inner loop: columns j .. j+7 ----
.Lin8:
	cmp	%r12, %rax
	jge	.Lin4
	vmovupd	(%rbx,%rax,8), %ymm1		# A[i][j..j+3]
	vmovupd	32(%rbx,%rax,8), %ymm2		# A[i][j+4..j+7]
	vmovupd	(%rcx,%rax,8), %ymm3		# s[j..j+3]
	vmovupd	32(%rcx,%rax,8), %ymm10		# s[j+4..j+7]
	vmovupd	(%r9,%rax,8), %ymm8		# p[j..j+3]
	vmovupd	32(%r9,%rax,8), %ymm9		# p[j+4..j+7]

	vmulpd	%ymm0, %ymm1, %ymm6		# r[i] * A (first half)
	vaddpd	%ymm6, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)		# s[j..j+3] updated

	vmulpd	%ymm0, %ymm2, %ymm7		# r[i] * A (second half)
	vaddpd	%ymm7, %ymm10, %ymm10
	vmovupd	%ymm10, 32(%rcx,%rax,8)		# s[j+4..j+7] updated

	vmulpd	%ymm8, %ymm1, %ymm6		# A * p (first half)
	vaddpd	%ymm6, %ymm4, %ymm4

	vmulpd	%ymm9, %ymm2, %ymm7		# A * p (second half)
	vaddpd	%ymm7, %ymm5, %ymm5

	add	$8, %rax
	jmp	.Lin8

	# ---- conditional 4-wide step (at most once) ----
.Lin4:
	test	$4, %edi
	je	.Lhsum
	vmovupd	(%rbx,%rax,8), %ymm1		# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm3		# s[j..j+3]
	vmovupd	(%r9,%rax,8), %ymm8		# p[j..j+3]

	vmulpd	%ymm0, %ymm1, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)		# s[j..j+3] updated

	vmulpd	%ymm8, %ymm1, %ymm6		# A * p
	vaddpd	%ymm6, %ymm4, %ymm4

	add	$4, %rax

	# ---- horizontal reduction of q accumulators ----
.Lhsum:
	vaddpd	%ymm5, %ymm4, %ymm4		# merge the two chains
	vextractf128 $1, %ymm4, %xmm5		# high 128 bits
	vaddpd	%xmm5, %xmm4, %xmm4		# lane sums in 2 lanes
	vunpckhpd %xmm4, %xmm4, %xmm5		# bring lane 1 down to lane 0
	vaddsd	%xmm5, %xmm4, %xmm4		# xmm4 lane0 = vector partial sum

	# ---- scalar tail: at most 3 iterations ----
.Lin1:
	cmp	%rdi, %rax
	jge	.Lstore_q
	vmovsd	(%rbx,%rax,8), %xmm1		# A[i][j]
	vmulsd	%xmm0, %xmm1, %xmm6		# r[i] * A[i][j] (lane 0 of broadcast)
	vmovsd	(%rcx,%rax,8), %xmm3
	vaddsd	%xmm6, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)		# s[j] updated
	vmulsd	(%r9,%rax,8), %xmm1, %xmm6	# A[i][j] * p[j]
	vaddsd	%xmm6, %xmm4, %xmm4		# q accumulator
	add	$1, %rax
	jmp	.Lin1

.Lstore_q:
	vmovsd	%xmm4, (%r8,%r11,8)		# q[i] = row dot product

	add	$1, %r11
	cmp	%rsi, %r11
	jl	.Louter

	# ---------------- epilogue ----------------
	vzeroupper
	pop	%r12
	pop	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
