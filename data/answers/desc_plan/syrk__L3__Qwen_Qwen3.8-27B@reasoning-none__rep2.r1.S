	.file	"syrk.S"
	.text
	.globl	syrk
	.type	syrk, @function

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	# Args: %rdi=n, %rsi=m, %rdx=alpha(bits), %rcx=beta(bits), %r8=C, %r9=A
	movq	%rdi, %rbx	# rbx = n
	movq	%rsi, %r12	# r12 = m
	movq	%r8, %r13	# r13 = C
	movq	%r9, %r14	# r14 = A
	movq	%rdx, 16(%rsp)	# alpha
	movq	%rcx, 24(%rsp)	# beta

	# m/4 and m%4
	movq	%r12, %r15
	shrq	%r15, 2		# r15 = m/4
	movq	%r12, %rax
	movl	%eax, %ecx		# ecx = m%4
	andl	$3, %ecx

	# alpha -> xmm0, beta -> xmm1
	movsd	16(%rsp), %xmm0
	movsd	24(%rsp), %xmm1

	# i = 0
	movl	$0, %esi

.Louter:
	cmpl	%ebx, %esi
	je	.Ldone
	movl	$0, %edi		# j = 0

.Lmid:
	cmpl	%esi, %edi
	ja	.Lnext_i

	# Zero accumulator (1 ymm for 4-lane dot product)
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = accumulator

	# ptrA_i = A + i*m*8, ptrA_j = A + j*m*8
	movq	%r12, %rax
	imulq	%rsi, %rax		# rax = i*m (esi in rsi? No, esi is i, but we used %rsi for m earlier)
	# Wait: %rsi was m, but we overwrote it? No, %rsi is still m? 
	# Actually, in the previous code, %rsi was used as m. But now we have esi=i.
	# We need to be careful: %rsi is m (from original arg), %esi is i (lower 32 bits).
	# But imulq uses full 64-bit. Let's use %esi for i and %r12 for m.
	# Actually, let's redo address calculation cleanly.
	
	# C[i][j] address: C + (i*n + j)*8
	# A[i][k] address: A + i*m + k
	# A[j][k] address: A + j*m + k
	
	# For A[i][k] base: A + i*m
	movq	%r12, %rax
	imulq	%rsi, %rax		# rax = m * i? No, %rsi is m, %esi is i. But %esi is 32-bit.
	# We need to use %esi as 32-bit, sign-extend? n and m are long (64-bit).
	# But in the loop, i is at most n-1. If n fits in 32 bits, we're fine.
	# Let's assume n and m fit in 32 bits for simplicity, or use 64-bit.
	# Let's use 64-bit for safety.
	
	# Actually, let's re-think the register usage.
	# %rbx = n (64-bit)
	# %r12 = m (64-bit)
	# %esi = i (32-bit, but we can use %rsi? No, %rsi was m)
	# Let's use %r14 for i, but %r14 is A base.
	# Let's use %eax for i (32-bit), since n is at most 2^32-1 in practice.
	
	# For now, let's assume i and j fit in 32 bits.
	
	# A[i][0] = A + i*m
	movl	%esi, %eax
	imulq	%r12, %rax		# rax = i * m (64-bit result)
	shlq	$3, %rax		# rax = i * m * 8
	leaq	(%r14, %rax), %r8	# r8 = &A[i][0]
	
	# A[j][0] = A + j*m
	movl	%edi, %eax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r14, %rax), %r9	# r9 = &A[j][0]

	# Vector loop
	movq	%r15, %rax	# rax = m/4
	je	.Lrem

.Lvec:
	vmovupd	(%r8), %ymm3
	vmovupd	(%r9), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jne	.Lvec

	# Remainder
	movl	%ecx, %eax	# eax = m%4
	je	.Ldot_done

.Lrem:
	vmovsd	(%r8), %xmm5
	vmovsd	(%r9), %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	addq	$8, %r8
	addq	$8, %r9
	decl	%eax
	jne	.Lrem

.Ldot_done:
	# Horizontal sum ymm2
	vextractf128	$1, %ymm2, %xmm3	# high 128
	vaddpd	%xmm2, %xmm3, %xmm3	# low + high (2 doubles)
	vextractf128	$1, %xmm3, %xmm4	# upper double
	vaddsd	%xmm3, %xmm4, %xmm4	# scalar dot product

	# C[i][j] = alpha*dot + beta*C[i][j]
	# C[i][j] address: C + (i*n + j)*8
	movl	%esi, %eax
	imulq	%rbx, %rax		# rax = i * n
	addl	%edi, %eax		# rax = i*n + j
	shlq	$3, %rax		# rax = (i*n + j) * 8
	leaq	(%r13, %rax), %rax	# rax = &C[i][j]
	
	movsd	(%rax), %xmm5
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * dot
	vmulsd	%xmm1, %xmm5, %xmm5	# beta * C
	vaddsd	%xmm5, %xmm4, %xmm4
	movsd	%xmm4, (%rax)

.Lnext_i:
	incl	%edi
	jmp	.Lmid

.Ldone:
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack, "", @progbits
