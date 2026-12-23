	.file	"dot.S"
	.text

	.globl	dot
	.type	dot, @function
dot:
	# System V: rdi = n, rsi = x, rdx = y, result in xmm0
	mov	%rdi, %rax		# rax = n
	and	$-4, %rax		# rax = n & -3 (vector part length: n & ~3)
	xor	%rcx, %rcx		# i = 0
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0.0 x 4

# ---- vector part: i = 0 .. (n & ~3) - 1, step 4 ------------------------
.Lvec:
	cmp	%rax, %rcx		# i >= n & ~3  -> done
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	add	$4, %rcx
	jmp	.Lvec

# ---- horizontal reduction of the 4 accumulator lanes ------------------
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# upper 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# [s0+s2, s1+s3]
	vpermilpd	$1, %xmm0, %xmm1	# swap the two doubles
	vaddpd	%xmm1, %xmm0, %xmm0		# total sum in both lanes

# ---- scalar part: the remaining i = (n & ~3) .. n-1 ------------------
.Lscalar:
	cmp	%rdi, %rcx		# i >= n  -> done
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper			# keeps the result in xmm0
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
