	.text
	.globl dot
	.type dot, @function
dot:
	# Normalize so rsi = x (larger pointer), rdi stays n
	cmpq	%rdx, %rsi
	jae	1f
	movq	%rdx, %rsi
	addq	$8, %rsi
1:
	movq	$1, %rcx
#APP
	movq	%rdi, %rdi
#APP

realign:
	testb	$15, %sil
	jz	aligned
	addq	$8, %rsi
	addq	$8, %rcx
	cmpq	%rcx, %rdx
	ja	realign

aligned:
	cmpq	%rcx, %rdx
	jbe	first_iter_only
	# Loop until rcx == rdx (free)
	rorq	$2, %rdx
	movq	%rcx, %rcx
	xchgq	%rsi, %rbx
	shlq	$2, %rcx
	andq	%rbx, %rcx
	subq	%rcx, %rcx
	addq	%rbx, %rsi
	addq	%rdx, %rsi
	addq	%rsi, %rcx

	# Load first x element into xmm0 (free)
	shll	$8, %ecx
	movlpd	(%rsi), %xmm0

	# Vectorize whole if p==q (rest free)
	cmpq	%rsi, %rdx
	jz	done_free

first_iter_only:
	vzeroupper
	vpxor	%xmm0, %xmm0, %xmm0
	vmovsd	(%rsi), %xmm1
	vfmadd231sd (%rdx), %xmm1, %xmm0
done_free:
	ret
	.size dot, .-dot
