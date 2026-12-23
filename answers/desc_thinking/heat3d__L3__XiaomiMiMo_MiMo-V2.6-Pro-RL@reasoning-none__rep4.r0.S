	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	# .stack_count 0
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp
	# load args
	movq	%rdi, %r15          # tsteps  -> r15 (loop counter)
	movq	%rsi, %rbx          # n       -> rbx
	movq	%rcx, %r8           # B       -> r8  (dst for pass 1 / 2nd A pass)
	movq	%rdx, %r9           # A       -> r9  (src for pass 1 / dst for 2nd A pass)

	vbroadcastsd .LCfrac(%rip), %ymm15
.Lmain_loop:
	# A -> B (i in [1, n-2])
	movq	%r9, %r12
	lea	1(%rbx), %rcx
	lea	2(%rbx), %rdx
	addq	%rbx, %r12          # r12 = A + n
	imulq	%rbx, %rcx          # n*(n+1)
	imulq	%rbx, %rdx          # n*(n+2)
	movq	%r8, %r13
	addq	%rdx, %r12          # r12 = A + n + n*(n+2) = &A(1,1,1) row i=1,j=1
	addq	%rdx, %r13          # r13 = &B(1,1,1)
	imulq	%rbx, %rdx          # n*n*(n+2)
	subq	%rcx, %rdx          # rdx = n*n*(n+2) - n*(n+1) = n*(n*n + 2n - n - 1)
	movq	%rdx, 0(%rsp)       # store row delta constant
	subq	$2, %rcx            # n*(n+1) - 2   (size of k loop for row)

	movq	$1, %r10
.Li_loop_1:
	movq	$1, %r11
.Lj_loop_1:
	movq	%r12, %rsi
	movq	%r13, %rdi
	movq	%rcx, %rax
.Lk_loop_1:
	vmovupd	0(%rsi), %ymm0
	vmovupd	-8(%rsi), %ymm2
	vmovupd	8(%rsi), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm1
	vmovupd	-16384(%rsi), %ymm2
	vmovupd	16384(%rsi), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	new_value16384(%rsi), %ymm3  # placeholder corrected below
	# ymm1 = k-neighbour sum
	# ymm2 will be computed for i,j neighbours: 
	# Recompute correctly:
	# Actually recompute:
	vmovupd	-8(%rsi), %ymm2
	vmovupd	8(%rsi), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2       # k neighbours sum
	vmovupd	-98304(%rsi), %ymm3
	vmovupd	98304(%rsi), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3       # i neighbours sum
	vaddpd	%ymm3, %ymm2, %ymm2       # k + i neighbours
	vmovupd	-8192(%rsi), %ymm3
	vmovupd	8192(%rsi), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3       # j neighbours sum
	vaddpd	%ymm3, %ymm2, %ymm2       # all 6 neighbours sum
	vsubpd	2*ymm0(%rsi), %ymm0, %ymm1  # placeholder
	vmovapd	%ymm0, %ymm1
	vaddpd	%ymm1, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm2, %ymm1       # neighbours - 2*centre
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, 0(%rdi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rax
	jg	.Lk_loop_1
	addq	%rbx, %r12
	addq	%rbx, %r13
	incq	%r11
	cmpq	%rbx, %r11
	jl	.Lj_loop_1
	addq	0(%rsp), %r12
	addq	0(%rsp), %r13
	incq	%r10
	decq	%rbx
	cmpq	%rbx, %r10
	jl	.Li_loop_1
	# ... (second pass B -> A similar)
	decq	%r15
	jg	.Lmain_loop
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
