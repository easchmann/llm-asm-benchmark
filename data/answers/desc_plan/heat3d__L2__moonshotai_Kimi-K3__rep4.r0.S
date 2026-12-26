	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use after setup:
#   rdi  = step countdown          r8  =  8*n   (j stride, bytes)
#   rdx  = current src base        r9  =  8*n*n (i stride, bytes)
#   rcx  = current dst base        r15 = -8*n
#   r10  = m = n-2 (interior size) rsi = -8*n*n
#   r11  = dst - src (bytes)       r12 = plane walker &src(i,0,0)
#   r13  = row walker &src(i,j,0)  rbx = i countdown
#   rax  = center walker p         rbp = j countdown
#   r14  = row end pointer         ymm15 = 0.125 in all lanes

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rsi,8), %r8		# r8 = 8n
	movq	%rsi, %r9
	imulq	%rsi, %r9
	shlq	$3, %r9			# r9 = 8n^2
	leaq	-2(%rsi), %r10		# r10 = m = n-2
	movq	%r8, %r15
	negq	%r15			# r15 = -8n
	movq	%r9, %rsi
	negq	%rsi			# rsi = -8n^2
	vbroadcastsd .LC0(%rip), %ymm15	# 0.125

	testq	%rdi, %rdi
	jz	.Ldone

.Lstep:
# ---------------- sweep 1: dst = rcx, src = rdx ----------------
	movq	%rcx, %r11
	subq	%rdx, %r11		# r11 = dst - src
	leaq	(%rdx,%r9), %r12	# &src(1,0,0)
	movq	%r10, %rbx		# i trips = m
.Ls1_i:
	leaq	(%r12,%r8), %r13	# &src(i,1,0)
	movq	%r10, %rbp		# j trips = m
.Ls1_j:
	leaq	8(%r13), %rax		# p = &src(i,j,1)
	movq	%r10, %r14
	andq	$-4, %r14		# m & ~3
	leaq	8(%r13,%r14,8), %r14	# vector-section end
	cmpq	%r14, %rax
	jae	.Ls1_tail
.Ls1_vec:
	vmovupd	(%rax), %ymm0		# c
	vmovupd	8(%rax), %ymm1		# k+1
	vmovupd	-8(%rax), %ymm2		# k-1
	vmovupd	(%rax,%r8), %ymm3	# j+1
	vmovupd	(%rax,%r15), %ymm4	# j-1
	vmovupd	(%rax,%r9), %ymm5	# i+1
	vmovupd	(%rax,%rsi), %ymm6	# i-1
	vaddpd	%ymm0, %ymm0, %ymm7	# 2c
	vsubpd	%ymm7, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1	# Dk
	vsubpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3	# Dj
	vsubpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5	# Di
	vaddpd	%ymm3, %ymm5, %ymm5	# Di+Dj
	vaddpd	%ymm1, %ymm5, %ymm5	# (Di+Dj)+Dk
	vmulpd	%ymm15, %ymm5, %ymm5	# 0.125*s
	vaddpd	%ymm0, %ymm5, %ymm5	# c + 0.125*s
	vmovupd	%ymm5, (%rax,%r11)
	addq	$32, %rax
	cmpq	%r14, %rax
	jb	.Ls1_vec
.Ls1_tail:
	leaq	8(%r13,%r10,8), %r14	# whole-row end
	cmpq	%r14, %rax
	jae	.Ls1_row
.Ls1_sc:
	vmovsd	(%rax), %xmm0
	vmovsd	8(%rax), %xmm1
	vmovsd	-8(%rax), %xmm2
	vmovsd	(%rax,%r8), %xmm3
	vmovsd	(%rax,%r15), %xmm4
	vmovsd	(%rax,%r9), %xmm5
	vmovsd	(%rax,%rsi), %xmm6
	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm0, %xmm5, %xmm5
	vmovsd	%xmm5, (%rax,%r11)
	addq	$8, %rax
	cmpq	%r14, %rax
	jb	.Ls1_sc
.Ls1_row:
	addq	%r8, %r13		# next j
	decq	%rbp
	jnz	.Ls1_j
	addq	%r9, %r12		# next i
	decq	%rbx
	jnz	.Ls1_i

	xchgq	%rdx, %rcx

# ---------------- sweep 2: dst = rcx, src = rdx ----------------
	movq	%rcx, %r11
	subq	%rdx, %r11		# r11 = dst - src
	leaq	(%rdx,%r9), %r12	# &src(1,0,0)
	movq	%r10, %rbx		# i trips = m
.Ls2_i:
	leaq	(%r12,%r8), %r13	# &src(i,1,0)
	movq	%r10, %rbp		# j trips = m
.Ls2_j:
	leaq	8(%r13), %rax		# p = &src(i,j,1)
	movq	%r10, %r14
	andq	$-4, %r14		# m & ~3
	leaq	8(%r13,%r14,8), %r14	# vector-section end
	cmpq	%r14, %rax
	jae	.Ls2_tail
.Ls2_vec:
	vmovupd	(%rax), %ymm0
	vmovupd	8(%rax), %ymm1
	vmovupd	-8(%rax), %ymm2
	vmovupd	(%rax,%r8), %ymm3
	vmovupd	(%rax,%r15), %ymm4
	vmovupd	(%rax,%r9), %ymm5
	vmovupd	(%rax,%rsi), %ymm6
	vaddpd	%ymm0, %ymm0, %ymm7
	vsubpd	%ymm7, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vsubpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vsubpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm1, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm5
	vmovupd	%ymm5, (%rax,%r11)
	addq	$32, %rax
	cmpq	%r14, %rax
	jb	.Ls2_vec
.Ls2_tail:
	leaq	8(%r13,%r10,8), %r14	# whole-row end
	cmpq	%r14, %rax
	jae	.Ls2_row
.Ls2_sc:
	vmovsd	(%rax), %xmm0
	vmovsd	8(%rax), %xmm1
	vmovsd	-8(%rax), %xmm2
	vmovsd	(%rax,%r8), %xmm3
	vmovsd	(%rax,%r15), %xmm4
	vmovsd	(%rax,%r9), %xmm5
	vmovsd	(%rax,%rsi), %xmm6
	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm0, %xmm5, %xmm5
	vmovsd	%xmm5, (%rax,%r11)
	addq	$8, %rax
	cmpq	%r14, %rax
	jb	.Ls2_sc
.Ls2_row:
	addq	%r8, %r13		# next j
	decq	%rbp
	jnz	.Ls2_j
	addq	%r9, %r12		# next i
	decq	%rbx
	jnz	.Ls2_i

	xchgq	%rdx, %rcx		# restore roles for next step
	decq	%rdi
	jnz	.Lstep

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align 8
.LC0:
	.double	0.125
