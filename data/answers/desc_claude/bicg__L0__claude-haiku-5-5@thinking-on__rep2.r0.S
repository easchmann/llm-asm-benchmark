	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Register use:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
#   r10 = r (7th argument, read from the stack)
#   r11 = i (row index), rax = j (column index)
#   r12 = pointer to row i of A
#   r13 = scratch index

bicg:
	mov	8(%rsp), %r10		# 7th argument: r
	push	%r12
	push	%r13

	# s[0..m) = 0.0  (4 doubles per iteration, then scalar tail)
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%eax, %eax
zero_vec:
	lea	4(%rax), %r11
	cmp	%rdi, %r11
	jg	zero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	mov	%r11, %rax
	jmp	zero_vec
zero_tail:
	cmp	%rdi, %rax
	jge	zero_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	zero_tail
zero_done:

	# for each row i
	xor	%r11d, %r11d
row_loop:
	cmp	%rsi, %r11
	jge	rows_done

	# r12 = A + i*m (in elements), then scaled to bytes by 8 in the lea
	mov	%r11, %r12
	imul	%rdi, %r12
	lea	(%rdx,%r12,8), %r12

	# broadcast r[i] into ymm2 and xmm2
	vmovsd	(%r10,%r11,8), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# s[j] += r[i] * A[i*m+j], vectorized over j.
	# Each s[j] receives the same sequence of operations as the reference.
	xor	%eax, %eax
s_vec:
	lea	4(%rax), %r13
	cmp	%rdi, %r13
	jg	s_tail
	vmovupd	(%r12,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	mov	%r13, %rax
	jmp	s_vec
s_tail:
	cmp	%rdi, %rax
	jge	s_done
	vmovsd	(%r12,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	inc	%rax
	jmp	s_tail
s_done:

	# q[i] = sum_j A[i*m+j] * p[j], accumulated sequentially in j
	# to keep the same rounding order as the reference.
	vxorpd	%xmm5, %xmm5, %xmm5
	xor	%eax, %eax
q_loop:
	cmp	%rdi, %rax
	jge	q_done
	vmovsd	(%r12,%rax,8), %xmm3
	vmulsd	(%r9,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	inc	%rax
	jmp	q_loop
q_done:
	vmovsd	%xmm5, (%r8,%r11,8)

	inc	%r11
	jmp	row_loop
rows_done:

	vzeroupper
	pop	%r13
	pop	%r12
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
