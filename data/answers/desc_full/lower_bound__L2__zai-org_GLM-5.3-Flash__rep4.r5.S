# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU assembler, AT&T syntax, x86-64 System V.  AVX2 only.

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.align	16
lower_bound:
	push	%rbx

	mov	%rdi, %rbx			# rbx = n

	lea	-1(%rdi), %rax
	vmovq	%rax, %xmm0
	vpbroadcastq %xmm0, %ymm7		# ymm7 = n-1
	vmovq	%rdi, %xmm0
	vpbroadcastq %xmm0, %ymm9		# ymm9 = n
	mov	$1, %eax
	vmovq	%rax, %xmm0
	vpbroadcastq %xmm0, %ymm10		# ymm10 = 1

	mov	%rdx, %r9			# r9 = queries remaining
	mov	%rcx, %r10			# r10 = keys pointer
	mov	%r8,  %r11			# r11 = idx pointer

.Lchunk:
	cmp	$4, %r9
	jb	.Ltail
	sub	$4, %r9

	vmovdqu	(%r10), %ymm0			# ymm0 = 4 keys
	add	$32, %r10
	vpxor	%ymm1, %ymm1, %ymm1		# ymm1 = lo = 0
	vmovdqa	%ymm9, %ymm2			# ymm2 = hi = n

	mov	%rbx, %rax
	bsr	%rax, %rax
	inc	%rax				# rax = bsr(n)+1 iterations

.Lsearch:
	# active lanes: hi > lo
	vpcmpgtq %ymm1, %ymm2, %ymm5		# ymm5 = (hi > lo)

	# mid = lo + (hi - lo)/2
	vpsubq	%ymm1, %ymm2, %ymm3		# hi - lo
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3		# mid

	# clamp mid to n-1 so dead lanes parked at index n gather safely
	vpcmpgtq %ymm7, %ymm3, %ymm8		# mid > n-1 ?
	vpsubq	%ymm7, %ymm3, %ymm4		# mid - (n-1)
	vpand	%ymm8, %ymm4, %ymm4
	vpsubq	%ymm4, %ymm3, %ymm3		# clamped mid

	# gather sorted[mid]; mask == destination == ymm4, primed all-ones
	vpcmpeqd %ymm4, %ymm4, %ymm4
	vpgatherqq %ymm4, (%rsi,%ymm3,8), %ymm4

	# c = (key > sorted[mid]) & active
	vpcmpgtq %ymm4, %ymm0, %ymm8
	vpand	%ymm5, %ymm8, %ymm8

	# lo += (mid + 1 - lo) & c
	vpaddq	%ymm10, %ymm3, %ymm6		# mid + 1
	vpsubq	%ymm1, %ymm6, %ymm6		# mid + 1 - lo
	vpand	%ymm8, %ymm6, %ymm6
	vpaddq	%ymm6, %ymm1, %ymm1		# lo update

	# hi -= (hi - mid) & ~c & active
	vpcmpeqd %ymm6, %ymm6, %ymm6		# ymm6 = all ones (fresh)
	vpxor	%ymm6, %ymm8, %ymm6		# ~c
	vpsubq	%ymm3, %ymm2, %ymm8		# hi - mid
	vpand	%ymm6, %ymm8, %ymm8
	vpand	%ymm5, %ymm8, %ymm8		# & active
	vpsubq	%ymm8, %ymm2, %ymm2		# hi update

	dec	%rax
	jnz	.Lsearch

	vmovdqu	%ymm1, (%r11)			# lo == answer for each lane
	add	$32, %r11
	jmp	.Lchunk

.Ltail:
	test	%r9, %r9
	jz	.Ldone

.Lsq:
	mov	(%r10), %rax			# key
	add	$8, %r10
	xor	%edi, %edi			# lo = 0
	mov	%rbx, %rdx			# hi = n
.Lsbin:
	cmp	%rdx, %rdi			# lo >= hi ?
	jae	.Lsd
	mov	%rdx, %rcx
	sub	%rdi, %rcx
	shr	$1, %rcx
	add	%rdi, %rcx			# mid = lo + (hi-lo)/2
	cmp	(%rsi,%rcx,8), %rax		# key - sorted[mid]
	jg	.Llo				# key > sorted[mid]
	mov	%rcx, %rdx			# else sorted[mid] >= key -> hi = mid
	jmp	.Lsbin
.Llo:
	lea	1(%rcx), %rdi			# lo = mid + 1
	jmp	.Lsbin
.Lsd:
	mov	%rdi, (%r11)
	add	$8, %r11
	dec	%r9
	jnz	.Lsq

.Ldone:
	vzeroupper
	pop	%rbx
	ret

	.size	lower_bound, .-lower_bound
