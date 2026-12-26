	.file	"jacobi2d.S"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.p2align 4
jacobi2d:
	# ----- prologue: save every callee-saved register we use -----
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# --- degenerate cases: nothing to do, no memory touched ---
	testq	%rdi, %rdi		# tsteps <= 0 ?
	jle	.Lexit
	cmpq	$2, %rsi		# n <= 2 ? (no interior cell)
	jle	.Lexit

	# ----- persistent state -----
	movq	%rdi, %r15		# r15 = tsteps
	leaq	-2(%rsi), %r13		# r13 = m = n-2  (interior rows/cols)
	movq	%rsi, %r12
	salq	$3, %r12		# r12 = S = 8*n  (row stride in bytes)
	movq	%rdx, %r14		# r14 = A base
	movq	%rcx, %rbx		# rbx = B base

	# 0.2 in all four lanes of ymm15; xmm15 then holds it in both lanes
	vbroadcastsd	.LC0(%rip), %ymm15

	.p2align 4
.Ltstep:				# for (t = 0; t < tsteps; t++)
	movl	$2, %ebp		# two passes per time step
	movq	%r14, %rsi		# src = A
	movq	%rbx, %rdx		# dst = B

	.p2align 4
.Lpass:					# --- one sweep: dst <- stencil(src) ---
	leaq	8(%rsi), %r8		# p_up   : row i-1, column 1
	leaq	8(%rsi,%r12), %r9	# p_mid  : row i,   column 1
	leaq	8(%rsi,%r12,2), %r10	# p_down : row i+1, column 1
	leaq	8(%rdx,%r12), %r11	# p_dst  : row i,   column 1 (dst)
	movq	%r13, %rdi		# row counter = m

	.p2align 4
.Lrow:
	xorl	%eax, %eax		# ix = 0 (byte offset from column 1)
	movl	%r13d, %ecx
	shrl	$2, %ecx		# vcount = floor(m/4)
	je	.Ltail

	.p2align 4
.Lvec:					# ---- main 4-wide AVX loop ----
	vmovupd	(%r8,%rax), %ymm0	# up
	vmovupd	-8(%r9,%rax), %ymm1	# left
	vmovupd	(%r9,%rax), %ymm2	# centre
	vmovupd	8(%r9,%rax), %ymm3	# right
	vmovupd	(%r10,%rax), %ymm4	# down
	# sum in the order centre, left, right, up, down
	vaddpd	%ymm1, %ymm2, %ymm5	# centre + left
	vaddpd	%ymm3, %ymm5, %ymm5	# + right
	vaddpd	%ymm0, %ymm5, %ymm5	# + up
	vaddpd	%ymm4, %ymm5, %ymm5	# + down
	vmulpd	%ymm15, %ymm5, %ymm5	# * 0.2
	vmovupd	%ymm5, (%r11,%rax)
	addq	$32, %rax
	decl	%ecx
	jnz	.Lvec

.Ltail:					# ---- remainder: 2-wide then 1-wide ----
	testb	$2, %r13b		# rem = m & 3
	je	.Ltail1

	vmovupd	(%r8,%rax), %xmm0	# up
	vmovupd	-8(%r9,%rax), %xmm1	# left
	vmovupd	(%r9,%rax), %xmm2	# centre
	vmovupd	8(%r9,%rax), %xmm3	# right
	vmovupd	(%r10,%rax), %xmm4	# down
	vaddpd	%xmm1, %xmm2, %xmm5	# centre + left
	vaddpd	%xmm3, %xmm5, %xmm5	# + right
	vaddpd	%xmm0, %xmm5, %xmm5	# + up
	vaddpd	%xmm4, %xmm5, %xmm5	# + down
	vmulpd	%xmm15, %xmm5, %xmm5	# * 0.2  (xmm15 = [0.2, 0.2])
	vmovupd	%xmm5, (%r11,%rax)
	addq	$16, %rax

.Ltail1:
	testb	$1, %r13b
	je	.Lnextrow

	vmovsd	(%r8,%rax), %xmm0	# up
	vmovsd	-8(%r9,%rax), %xmm1	# left
	vmovsd	(%r9,%rax), %xmm2	# centre
	vmovsd	8(%r9,%rax), %xmm3	# right
	vmovsd	(%r10,%rax), %xmm4	# down
	vaddsd	%xmm1, %xmm2, %xmm5	# centre + left
	vaddsd	%xmm3, %xmm5, %xmm5	# + right
	vaddsd	%xmm0, %xmm5, %xmm5	# + up
	vaddsd	%xmm4, %xmm5, %xmm5	# + down
	vmulsd	%xmm15, %xmm5, %xmm5	# * 0.2
	vmovsd	%xmm5, (%r11,%rax)

.Lnextrow:				# ---- next interior row ----
	addq	%r12, %r8
	addq	%r12, %r9
	addq	%r12, %r10
	addq	%r12, %r11
	decq	%rdi
	jnz	.Lrow

	# end of one sweep: swap src and dst for the next pass
	xchgq	%rsi, %rdx
	subl	$1, %ebp
	jnz	.Lpass

	subq	$1, %r15
	jnz	.Ltstep

	# ----- epilogue -----
.Lexit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
