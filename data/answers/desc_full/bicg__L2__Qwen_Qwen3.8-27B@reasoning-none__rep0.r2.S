	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
	movq	8(%rsp), %r10

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	# Zero s
	movq	%r12, %rax
	testq	%rax, %rax
	jle	.Lzs_done
.Lzs:
	decq	%rax
	movl	.Lzero, %eax
	movsd	%xmm0, (%rax, %r15, 8)
	jmp	.Lzs
.Lzs_done:

	# Zero q
	movq	%r13, %rax
	testq	%rax, %rax
	jle	.Lzq_done
.Lzq:
	decq	%rax
	movl	.Lzero, %eax
	movsd	%xmm0, (%rax, %r8, 8)
	jmp	.Lzq
.Lzq_done:

	# s[j] = sum_i A[i*m+j]*r[i]
	movq	%r12, %rax
	testq	%rax, %rax
	jle	.Ls_done
.Ls_j:
	decq	%rax
	movl	.Lzero, %eax
	movsd	%xmm0, %xmm0
	movq	%r13, %rcx
	testq	%rcx, %rcx
	jle	.Ls_ij_done
.Ls_i:
	decq	%rcx               # rcx = i
	movq	%rcx, %rbx         # rbx = i (save for r[i])
	movq	%r12, %rdx
	imulq	%rdx, %rcx         # rcx = i*m
	addq	%rax, %rcx         # rcx = i*m+j
	movsd	(%r14, %rcx, 8), %xmm1
	movsd	(%r10, %rbx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	jmp	.Ls_i
.Ls_ij_done:
	movsd	%xmm0, (%rax, %r15, 8)
	jmp	.Ls_j
.Ls_done:

	# q[i] = sum_j A[i*m+j]*p[j]
	movq	%r13, %rax
	testq	%rax, %rax
	jle	.Lq_done
.Lq_i:
	decq	%rax
	movq	%rax, %rbx         # rbx = i (save)
	movl	.Lzero, %eax
	movsd	%xmm0, %xmm0
	movq	%r12, %rcx
	testq	%rcx, %rcx
	jle	.Lq_ij_done
.Lq_j:
	decq	%rcx               # rcx = j
	movq	%r12, %rdx
	imulq	%rbx, %rdx         # rdx = i*m
	addq	%rcx, %rdx         # rdx = i*m+j
	movsd	(%r14, %rdx, 8), %xmm1
	movsd	(%r9, %rcx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	jmp	.Lq_j
.Lq_ij_done:
	movsd	%xmm0, (%rbx, %r8, 8)
	jmp	.Lq_i
.Lq_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.Lzero:
	.long	0
	.long	0
	.section	.note.GNU-stack, "", @progbits
