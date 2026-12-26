	.text
	.p2align 4
	.globl	lower_bound
	.type	lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	# r11 = bsr(n) + 1 = exact number of inner iterations (n >= 1)
	bsrq	%rdi, %r11
	addq	$1, %r11

	# r9 = q / 4 (vector blocks), edx = q % 4 (scalar tail)
	movq	%rdx, %r9
	shrq	$2, %r9
	andl	$3, %edx

	# vector constants: ymm12 = 0, ymm13 = 1 (x4), ymm11 = n (x4)
	vpxor	%xmm12, %xmm12, %xmm12
	movl	$1, %eax
	vmovq	%rax, %xmm13
	vpbroadcastq %xmm13, %ymm13
	vmovq	%rdi, %xmm11
	vpbroadcastq %xmm11, %ymm11

	testq	%r9, %r9
	jz	.Ltail_entry

	# ---- vector part: 4 keys per block, one 64-bit lane each ----
	# ymm0=key ymm1=first(result) ymm2=count ymm3=step ymm4=mid
	# ymm5=act(gather mask, destroyed) ymm6=keep ymm7=val ymm8=cond
	# ymm9=tmp(step+1/delta) ymm10=newt(taken count)
	.p2align 4
.Louter:
	vmovdqu	(%rcx), %ymm0			# 4 keys
	vpxor	%xmm1, %xmm1, %xmm1		# first = 0
	vmovdqa	%ymm11, %ymm2			# count = n
	movq	%r11, %r10			# inner counter

	.p2align 4
.Linner:
	vpsrlq	$1, %ymm2, %ymm3		# step = count >> 1
	vpcmpgtq %ymm12, %ymm2, %ymm5		# act = (count > 0)
	vmovdqa	%ymm5, %ymm6			# keep = act
	vpaddq	%ymm1, %ymm3, %ymm4		# mid = first + step
	vpgatherqq %ymm5, (%rsi,%ymm4,8), %ymm7	# val = sorted[mid], masked lanes untouched
	vpcmpgtq %ymm7, %ymm0, %ymm8		# cond = key > val  (i.e. val < key, signed)
	vpand	%ymm6, %ymm8, %ymm8		# cond &= keep (freeze finished lanes)
	vpaddq	%ymm3, %ymm13, %ymm9		# tmp = step + 1
	vpsubq	%ymm9, %ymm2, %ymm10		# newt = count - (step + 1)
	vpand	%ymm9, %ymm8, %ymm9		# delta = cond ? step+1 : 0
	vpaddq	%ymm9, %ymm1, %ymm1		# first += delta
	vpblendvb %ymm8, %ymm10, %ymm3, %ymm2	# count = cond ? newt : step
	decq	%r10
	jne	.Linner

	vmovdqu	%ymm1, (%r8)			# store 4 results
	addq	$32, %rcx
	addq	$32, %r8
	decq	%r9
	jne	.Louter

	# ---- scalar tail: q % 4 keys, branchless binary search ----
.Ltail_entry:
	testq	%rdx, %rdx
	jz	.Ldone

.Ltail_key:
	movq	(%rcx), %r9			# key
	movq	%rsi, %r10			# p = &sorted[first]
	movq	%rdi, %r11			# count = n

.Lscalar_inner:
	testq	%r11, %r11
	jz	.Lstore
	movq	%r11, %rax
	shrq	$1, %rax			# step = count >> 1
	movq	%rax, %r12			# not-taken count = step
	movq	%r11, %rbx
	subq	%rax, %rbx
	subq	$1, %rbx			# taken count = count - step - 1
	leaq	8(%r10,%rax,8), %r13		# candidate = &sorted[first+step+1]
	movq	(%r10,%rax,8), %rax		# value = sorted[first+step]
	cmpq	%r9, %rax			# value < key (signed)?
	cmovl	%r13, %r10			# if so: p = candidate
	movq	%r12, %r11			# count = step
	cmovl	%rbx, %r11			# if so: count = taken count
	jmp	.Lscalar_inner

.Lstore:
	subq	%rsi, %r10
	sarq	$3, %r10			# index = (p - sorted) / 8
	movq	%r10, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jne	.Ltail_key

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
