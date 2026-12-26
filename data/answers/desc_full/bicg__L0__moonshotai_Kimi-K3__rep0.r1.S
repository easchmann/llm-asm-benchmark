	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
bicg:
	movq	8(%rsp), %r10		# r (7th argument, load before push)
	pushq	%rbx

	movq	%rdi, %r11
	andq	$-4, %r11		# m4 = m rounded down to multiple of 4

	# for (j = 0; j < m; j++) s[j] = 0.0;
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzs_vec:
	cmpq	%r11, %rax
	jge	.Lzs_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzs_vec
.Lzs_tail:
	cmpq	%rdi, %rax
	jge	.Lzs_done
	movq	$0, (%rcx,%rax,8)	# 0.0 == all-zero bits
	incq	%rax
	jmp	.Lzs_tail
.Lzs_done:

	xorl	%ebx, %ebx		# i = 0
.Louter:
	cmpq	%rsi, %rbx
	jge	.Ldone

	vbroadcastsd (%r10,%rbx,8), %ymm1	# r[i] in all 4 lanes
	vxorpd	%ymm3, %ymm3, %ymm3	# vector accumulator for q[i]
	vxorpd	%xmm5, %xmm5, %xmm5	# scalar accumulator for the tail
	xorl	%eax, %eax		# j = 0

.Lvec:
	cmpq	%r11, %rax
	jge	.Ltail
	vmovupd	(%rdx,%rax,8), %ymm0	# a = A[i*m + j .. j+3]
	vmulpd	%ymm1, %ymm0, %ymm2	# r[i] * a
	vaddpd	(%rcx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)	# s[j..j+3] += r[i] * a
	vmulpd	(%r9,%rax,8), %ymm0, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3	# qacc += a * p[j..j+3]
	addq	$4, %rax
	jmp	.Lvec

.Ltail:
	cmpq	%rdi, %rax
	jge	.Lhsum
	vmovsd	(%rdx,%rax,8), %xmm0	# a = A[i*m + j]
	vmulsd	%xmm1, %xmm0, %xmm2
	vaddsd	(%rcx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)	# s[j] += r[i] * a
	vmovsd	(%r9,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5	# tail acc in xmm5, NOT ymm3:
					# vaddsd would zero ymm3[255:128]
	incq	%rax
	jmp	.Ltail

.Lhsum:
	# horizontal sum of ymm3 lanes -> xmm3 lane 0
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm5, %xmm3, %xmm3	# add tail contribution
	vmovsd	%xmm3, (%r8,%rbx,8)	# q[i] = sum

	leaq	(%rdx,%rdi,8), %rdx	# advance to next row of A
	incq	%rbx
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
