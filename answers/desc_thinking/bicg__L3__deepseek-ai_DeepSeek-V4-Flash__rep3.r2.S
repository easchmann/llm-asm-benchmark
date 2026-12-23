	.text
	.globl	bicg
	.type	bicg, @function

// void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
// System V x86-64:
// rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8] = r

bicg:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbx	// m
	mov	%rsi, %rbp	// n
	mov	%rdx, %r12	// A
	mov	%rcx, %r13	// s
	mov	%r8, %r14	// q
	mov	%r9, %r15	// p
	mov	56(%rsp), %rax	// r (after 6 pushes, at [rsp+56])

	// ---------- Compute s = A^T * r ----------
	xor	%r10d, %r10d	// i = 0
.L_BICG_S_LOOP:
	cmp	%rbx, %r10	// i < m ?
	jge	.L_BICG_S_DONE
	
	xorpd	%xmm0, %xmm0	// acc = 0.0
	xor	%r11d, %r11d	// j = 0
	mov	%r12, %rcx	// row_ptr = A
	
.L_BICG_S_INNER:
	cmp	%rbp, %r11	// j < n ?
	jge	.L_BICG_S_INNER_DONE
	
	movsd	(%rcx,%r10,8), %xmm1	// A[j*m + i]
	mulsd	(%rax,%r11,8), %xmm1	// r[j]
	addsd	%xmm1, %xmm0
	
	inc	%r11		// j++
	add	%rbx, %rcx	// row_ptr += m
	jmp	.L_BICG_S_INNER
	
.L_BICG_S_INNER_DONE:
	movsd	%xmm0, (%r13,%r10,8)	// s[i] = acc
	inc	%r10		// i++
	jmp	.L_BICG_S_LOOP
	
.L_BICG_S_DONE:

	// ---------- Compute q = A * p ----------
	xor	%r10d, %r10d	// j = 0
	mov	%r12, %rcx	// row_ptr = A
	
.L_BICG_Q_LOOP:
	cmp	%rbp, %r10	// j < n ?
	jge	.L_BICG_Q_DONE
	
	xorpd	%xmm0, %xmm0	// acc = 0.0
	xor	%r11d, %r11d	// i = 0
	
.L_BICG_Q_INNER:
	cmp	%rbx, %r11	// i < m ?
	jge	.L_BICG_Q_INNER_DONE
	
	movsd	(%rcx,%r11,8), %xmm1	// A[j*m + i]
	mulsd	(%r15,%r11,8), %xmm1	// p[i]
	addsd	%xmm1, %xmm0
	
	inc	%r11		// i++
	jmp	.L_BICG_Q_INNER
	
.L_BICG_Q_INNER_DONE:
	movsd	%xmm0, (%r14,%r10,8)	// q[j] = acc
	inc	%r10		// j++
	add	%rbx, %rcx	// row_ptr += m
	jmp	.L_BICG_Q_LOOP
	
.L_BICG_Q_DONE:

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	
	.size	bicg, .-bicg
