	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r = 8(%rsp)
bicg:
	mov	8(%rsp), %r10		# r10 = r
	mov	%rdi, %r11
	and	$-4, %r11		# r11 = m & -4 (vector bound)

	# --- clear s[0..m-1] ---
	xor	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear4:
	cmp	%r11, %rax
	jae	.Lclear1
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lclear4
.Lclear1:
	cmp	%rdi, %rax
	jae	.Lrow
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lclear1

	# --- main loop over rows ---
.Lrow:
	test	%rsi, %rsi
	je	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2	# dot-product accumulator
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] (all lanes)
	xor	%eax, %eax		# j = 0

	# vector part: 4 columns per iteration
.Lvec:
	cmp	%r11, %rax
	jae	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm4	# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# acc += A * p
	vmulpd	%ymm3, %ymm4, %ymm5	# A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s += A * r[i]
	add	$4, %rax
	jmp	.Lvec

	# horizontal sum of ymm2 -> xmm2 (low)
.Lreduce:
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	# scalar tail
.Lscalar:
	cmp	%rdi, %rax
	jae	.Lstore
	vmovsd	(%rdx,%rax,8), %xmm4	# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2	# acc += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm4, %xmm5	# A[i][j] * r[i]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] += ...
	inc	%rax
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm2, (%r8)		# q[i] = sum
	lea	(%rdx,%rdi,8), %rdx	# A += m (next row)
	add	$8, %r10		# r++
	add	$8, %r8			# q++
	dec	%rsi			# n--
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
