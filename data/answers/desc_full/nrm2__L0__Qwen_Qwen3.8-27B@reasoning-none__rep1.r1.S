	.file	"nrm2.S"
	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
.LFB0:
	.cfi_startproc
	pushq	%rbx
	.cfi_def_cfa_offset 16
	.cfi_offset 3, -16
	pushq	%rbp
	.cfi_def_cfa_offset 24
	.cfi_offset 6, -24
	pushq	%r12
	.cfi_def_cfa_offset 32
	.cfi_offset 11, -32
	pushq	%r13
	.cfi_def_cfa_offset 40
	.cfi_offset 12, -40
	pushq	%r14
	.cfi_def_cfa_offset 48
	.cfi_offset 13, -48

	# %rdi = n, %rsi = x
	movq	%rdi, %r12          # r12 = n
	movq	%rsi, %r13          # r13 = pointer to x

	# Initialize accumulator to 0.0
	pxor	%xmm0, %xmm0        # xmm0 = 0.0

	# Move n to a counter register
	movq	%r12, %rbx          # rbx = remaining elements

	# Handle scalar elements first if n < 8
	cmpq	$8, %rbx
	jge	.Lvector_start
	jmp	.Lscalar_loop

.Lscalar_loop:
	movsd	(%r13), %xmm1       # xmm1 = x[i]
	addq	$8, %r13              # r13 += 8
	mulsd	%xmm1, %xmm1        # xmm1 = x[i]*x[i]
	addsd	%xmm1, %xmm0        # xmm0 += x[i]*x[i]
	decq	%rbx
	jnz	.Lscalar_loop

	# Jump to vector start (rbx will be 0 or negative, so vector loop won't execute)
	jmp	.Lvector_done

.Lvector_start:
	cmpq	$8, %rbx
	jl	.Lvector_done

.Lvector_loop:
	# Load 4 chunks of 2 doubles each (8 doubles total)
	movupd	(%r13), %xmm1         # xmm1 = x[0], x[1]
	movupd	8(%r13), %xmm2        # xmm2 = x[2], x[3]
	movupd	16(%r13), %xmm3       # xmm3 = x[4], x[5]
	movupd	24(%r13), %xmm4       # xmm4 = x[6], x[7]

	# Square each
	mulpd	%xmm1, %xmm1
	mulpd	%xmm2, %xmm2
	mulpd	%xmm3, %xmm3
	mulpd	%xmm4, %xmm4

	# Add all to xmm0
	addpd	%xmm1, %xmm2
	addpd	%xmm3, %xmm4
	addpd	%xmm2, %xmm4
	addpd	%xmm4, %xmm0

	# Advance pointer and decrement counter
	addq	$64, %r13              # 8 doubles * 8 bytes = 64 bytes
	subq	$8, %rbx
	cmpq	$8, %rbx
	jge	.Lvector_loop

.Lvector_done:
	# Handle remaining scalar elements
	cmpq	$0, %rbx
	jle	.Lsqrt

.Lscalar_tail:
	movsd	(%r13), %xmm1
	addq	$8, %r13
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	decq	%rbx
	jnz	.Lscalar_tail

.Lsqrt:
	sqrtsd	%xmm0, %xmm0        # xmm0 = sqrt(xmm0)

	# Return value in xmm0
	popq	%r14
	.cfi_def_cfa_offset 40
	popq	%r13
	.cfi_def_cfa_offset 32
	popq	%r12
	.cfi_def_cfa_offset 24
	popq	%rbp
	.cfi_def_cfa_offset 16
	popq	%rbx
	.cfi_def_cfa 7, 8
	ret
	.cfi_endproc
.LFE0:
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
