	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
bicg:
	movq	8(%rsp), %rax		# rax = r (7th argument, on stack)
	pushq	%rbx
	pushq	%r12

	movq	%rdi, %r10		# r10 = m rounded down to multiple of 4
	andq	$-4, %r10
	movq	%rdi, %r12		# r12 = m rounded down to multiple of 8
	andq	$-8, %r12

	# for (i = 0; i < m; i++) s[i] = 0.0
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%r11, %r11
.Lzs_vec:
	cmpq	%r10, %r11
	jae	.Lzs_tail
	vmovupd	%ymm0, (%rcx,%r11,8)
	addq	$4, %r11
	jmp	.Lzs_vec
.Lzs_tail:
	cmpq	%rdi, %r11
	jae	.Lzs_done
	vmovsd	%xmm0, (%rcx,%r11,8)
	incq	%r11
	jmp	.Lzs_tail
.Lzs_done:

	xorq	%r11, %r11		# i = 0
.Louter:
	vbroadcastsd (%rax,%r11,8), %ymm1	# ymm1 = r[i] in all 4 lanes
	vxorpd	%ymm2, %ymm2, %ymm2	# q accumulator 0
	vxorpd	%ymm3, %ymm3, %ymm3	# q accumulator 1
	xorq	%rbx, %rbx		# j = 0

	# main inner loop: 8 doubles per iteration
.Lin8:
	cmpq	%r12, %rbx
	jae	.Lin8_done
	vmovupd	(%rdx,%rbx,8), %ymm4	# A[i][j..j+3]
	vmovupd	32(%rdx,%rbx,8), %ymm5	# A[i][j+4..j+7]
	vmovupd	(%r9,%rbx,8), %ymm6	# p[j..j+3]
	vfmadd231pd %ymm6, %ymm4, %ymm2	# acc0 += A*p
	vmovupd	32(%r9,%rbx,8), %ymm7	# p[j+4..j+7]
	vfmadd231pd %ymm7, %ymm5, %ymm3	# acc1 += A*p
	vmovupd	(%rcx,%rbx,8), %ymm6	# s[j..j+3]
	vfmadd231pd %ymm4, %ymm1, %ymm6	# s += r[i]*A
	vmovupd	%ymm6, (%rcx,%rbx,8)
	vmovupd	32(%rcx,%rbx,8), %ymm7	# s[j+4..j+7]
	vfmadd231pd %ymm5, %ymm1, %ymm7	# s += r[i]*A
	vmovupd	%ymm7, 32(%rcx,%rbx,8)
	addq	$8, %rbx
	jmp	.Lin8
.Lin8_done:

	# one 4-double block if (m & 4)
	cmpq	%r10, %rbx
	jae	.Lreduce
	vmovupd	(%rdx,%rbx,8), %ymm4
	vmovupd	(%r9,%rbx,8), %ymm6
	vfmadd231pd %ymm6, %ymm4, %ymm2
	vmovupd	(%rcx,%rbx,8), %ymm7
	vfmadd231pd %ymm4, %ymm1, %ymm7
	vmovupd	%ymm7, (%rcx,%rbx,8)
	addq	$4, %rbx
.Lreduce:

	# horizontal sum of ymm2/ymm3 into low lane of xmm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	# scalar tail: j = m & 3 remaining elements
.Lscalar:
	cmpq	%rdi, %rbx
	jae	.Lstore
	vmovsd	(%rdx,%rbx,8), %xmm4	# A[i][j]
	vfmadd231sd (%r9,%rbx,8), %xmm4, %xmm2	# q += A*p[j]
	vmovsd	(%rcx,%rbx,8), %xmm5	# s[j]
	vfmadd231sd %xmm1, %xmm4, %xmm5	# s[j] += r[i]*A
	vmovsd	%xmm5, (%rcx,%rbx,8)
	incq	%rbx
	jmp	.Lscalar
.Lstore:
	vmovsd	%xmm2, (%r8,%r11,8)	# q[i] = result
	leaq	(%rdx,%rdi,8), %rdx	# advance A to next row
	incq	%r11
	cmpq	%rsi, %r11
	jb	.Louter

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
