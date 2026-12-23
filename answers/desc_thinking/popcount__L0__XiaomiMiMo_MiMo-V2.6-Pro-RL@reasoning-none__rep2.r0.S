	.file	"popcount.c"
	.text
	.globl	popcount
	.type	popcount, @function
popcount:
.LFB0:
	.cfi_startproc
	pushq	%rbp
	.cfi_def_cfa_offset 16
	.cfi_offset 6, -16
	movq	%rsp, %rbp
	.cfi_def_cfa_register 6
	pushq	%rbx
	subq	$40, %rsp
	.cfi_offset 3, -24
	movq	%rdi, -40(%rbp)        # n
	movq	%rsi, -48(%rbp)        # a
	movq	%rdx, -56(%rbp)        # counts
	movq	$0, -32(%rbp)          # i = 0
	jmp	.L2
.L7:
	# Load v = a[i]
	movq	-32(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	movq	-48(%rbp), %rax
	addq	%rdx, %rax
	movq	(%rax), %rax
	movq	%rax, -24(%rbp)        # v
	movq	$0, -16(%rbp)          # c = 0
	jmp	.L3
.L4:
	movq	-24(%rbp), %rax
	subq	$1, %rax
	andq	%rax, -24(%rbp)        # v &= v - 1
	addq	$1, -16(%rbp)          # c++
.L3:
	cmpq	$0, -24(%rbp)
	jne	.L4
	# counts[i] = c
	movq	-32(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	movq	-56(%rbp), %rax
	addq	%rdx, %rax
	movq	-16(%rbp), %rdx
	movq	%rdx, (%rax)
	addq	$1, -32(%rbp)          # i++
.L2:
	movq	-40(%rbp), %rax
	cmpq	%rax, -32(%rbp)
	jl	.L7
	nop
	addq	$40, %rsp
	popq	%rbx
	popq	%rbp
	.cfi_def_cfa 7, 8
	ret
	.cfi_endproc
.LFE0:
	.size	popcount, .-popcount
	.ident	"GCC: (GNU) 11.3.0"
	.section	.note.GNU-stack,"",@progbits
