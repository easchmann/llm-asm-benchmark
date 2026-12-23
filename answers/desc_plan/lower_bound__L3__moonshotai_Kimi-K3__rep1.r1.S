	.text
	.globl	lower_bound
	.type	lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdx, %r10
	andq	$-4, %r10		# L = q & ~3
	xorl	%r9d, %r9d		# i = 0
	testq	%r10, %r10
	jz	.Lscalar_loop		# fewer than 4 keys: scalar only

	vmovq	%rdi, %xmm0		# AVX2 cannot broadcast from a GPR
	vpbroadcastq %xmm0, %ymm15	# ymm15 = broadcast n (VEX AVX2 form)
	vpcmpeqd %ymm14, %ymm14, %ymm14	# ymm14 = all ones (-1)

	# ---- vector loop: 4 keys per block ----
.Lvec_outer:
	vmovdqu	(%rcx,%r9,8), %ymm0	# ymm0 = vkeys
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = vlo = 0
	vmovdqa	%ymm15, %ymm2		# ymm2 = vhi = n

.Lvec_inner:
	vpcmpgtq %ymm1, %ymm2, %ymm5	# active = (vhi > vlo), signed
	vptest	%ymm5, %ymm5
	jz	.Lvec_store		# all lanes finished
	vmovdqa	%ymm5, %ymm12		# save active mask (gather kills its mask)
	vpsubq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3	# vmid = vlo + ((vhi - vlo) >> 1)
	vpgatherqq %ymm5, (%rsi,%ymm3,8), %ymm4	# vval = sorted[vmid] (active lanes)
	vpcmpgtq %ymm4, %ymm0, %ymm6	# smaller = (vkeys > vval)
	vpand	%ymm12, %ymm6, %ymm10	# m_lo = active & smaller
	vpandn	%ymm12, %ymm6, %ymm7	# m_hi = active & ~smaller
	vpsubq	%ymm14, %ymm3, %ymm8	# vmid + 1
	vpblendvb %ymm10, %ymm8, %ymm1, %ymm1	# vlo = m_lo ? mid+1 : vlo
	vpblendvb %ymm7, %ymm3, %ymm2, %ymm2	# vhi = m_hi ? mid : vhi
	jmp	.Lvec_inner

.Lvec_store:
	vmovdqu	%ymm1, (%r8,%r9,8)	# idx[i..i+3] = vlo
	addq	$4, %r9
	cmpq	%r9, %r10
	ja	.Lvec_outer

	# ---- scalar remainder loop ----
.Lscalar_loop:
	cmpq	%rdx, %r9
	jae	.Ldone
	movq	(%rcx,%r9,8), %rbx	# key
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %r10		# hi = n
.Lscalar_inner:
	cmpq	%r10, %r11		# lo >= hi ?
	jae	.Lscalar_store
	movq	%r10, %rax
	subq	%r11, %rax
	shrq	$1, %rax
	addq	%r11, %rax		# mid = lo + ((hi - lo) >> 1)
	movq	(%rsi,%rax,8), %r12	# val = sorted[mid]
	leaq	1(%rax), %r13		# mid + 1
	cmpq	%rbx, %r12		# flags from val - key
	cmovlq	%r13, %r11		# if val <  key: lo = mid + 1
	cmovgeq	%rax, %r10		# if val >= key: hi = mid
	jmp	.Lscalar_inner
.Lscalar_store:
	movq	%r11, (%r8,%r9,8)
	incq	%r9
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, . - lower_bound
	.section .note.GNU-stack,"",@progbits
