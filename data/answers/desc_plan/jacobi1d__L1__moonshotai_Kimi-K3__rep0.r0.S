	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section	.rodata.cst32,"aM",@progbits,32
	.align	32
.LC3:
	.double	3.0
	.double	3.0
	.double	3.0
	.double	3.0

	.text
# void jacobi1d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
jacobi1d:
	testq	%rdi, %rdi
	jle	.Ldone			# tsteps <= 0: nothing to do

	leaq	-2(%rsi), %rsi		# rsi = M = n - 2 (interior count)
	movq	%rsi, %rax
	shlq	$3, %rax		# rax = 8*M   (interior bytes)
	movq	%rsi, %r10
	andq	$-4, %r10
	shlq	$3, %r10		# r10 = 8*(M & ~3) (vector bytes)

	vmovapd	.LC3(%rip), %ymm3	# ymm3 = {3.0, 3.0, 3.0, 3.0}

.Louter:
	# ---- Sweep 1: A -> B ----
	movq	%rdx, %r8		# r8 = input  = A
	leaq	8(%rcx), %r9		# r9 = output+8 = B + 8
	xorl	%r11d, %r11d		# r11 = byte offset

.Lv1:
	cmpq	%r10, %r11
	jae	.Ls1
	vmovupd	(%r8,%r11), %ymm0	# left:   in[j..j+3]
	vmovupd	8(%r8,%r11), %ymm1	# center: in[j+1..j+4]
	vmovupd	16(%r8,%r11), %ymm2	# right:  in[j+2..j+5]
	vaddpd	%ymm1, %ymm0, %ymm0	# left + center
	vaddpd	%ymm2, %ymm0, %ymm0	# (left+center) + right
	vdivpd	%ymm3, %ymm0, %ymm0	# / 3.0
	vmovupd	%ymm0, (%r9,%r11)	# out[j+1..j+4]
	addq	$32, %r11
	jmp	.Lv1

.Ls1:
	cmpq	%rax, %r11
	jae	.Lsweep1_done
	vmovsd	(%r8,%r11), %xmm0	# in[j]
	vaddsd	8(%r8,%r11), %xmm0, %xmm0	# + in[j+1]
	vaddsd	16(%r8,%r11), %xmm0, %xmm0	# + in[j+2]
	vdivsd	%xmm3, %xmm0, %xmm0	# / 3.0
	vmovsd	%xmm0, (%r9,%r11)	# out[j+1]
	addq	$8, %r11
	jmp	.Ls1

.Lsweep1_done:
	# ---- Sweep 2: B -> A ----
	movq	%rcx, %r8		# r8 = input  = B
	leaq	8(%rdx), %r9		# r9 = output+8 = A + 8
	xorl	%r11d, %r11d		# r11 = byte offset

.Lv2:
	cmpq	%r10, %r11
	jae	.Ls2
	vmovupd	(%r8,%r11), %ymm0	# left:   in[j..j+3]
	vmovupd	8(%r8,%r11), %ymm1	# center: in[j+1..j+4]
	vmovupd	16(%r8,%r11), %ymm2	# right:  in[j+2..j+5]
	vaddpd	%ymm1, %ymm0, %ymm0	# left + center
	vaddpd	%ymm2, %ymm0, %ymm0	# (left+center) + right
	vdivpd	%ymm3, %ymm0, %ymm0	# / 3.0
	vmovupd	%ymm0, (%r9,%r11)	# out[j+1..j+4]
	addq	$32, %r11
	jmp	.Lv2

.Ls2:
	cmpq	%rax, %r11
	jae	.Lsweep2_done
	vmovsd	(%r8,%r11), %xmm0	# in[j]
	vaddsd	8(%r8,%r11), %xmm0, %xmm0	# + in[j+1]
	vaddsd	16(%r8,%r11), %xmm0, %xmm0	# + in[j+2]
	vdivsd	%xmm3, %xmm0, %xmm0	# / 3.0
	vmovsd	%xmm0, (%r9,%r11)	# out[j+1]
	addq	$8, %r11
	jmp	.Ls2

.Lsweep2_done:
	decq	%rdi
	jnz	.Louter

.Ldone:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
