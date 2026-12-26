	.text
	.globl	bicg
	.type	bicg, @function

// void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
// rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack+8 = r

bicg:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rdi, %r10		// m
	mov	%rsi, %r11		// n
	mov	%rdx, %r12		// A
	mov	%rcx, %r13		// s
	mov	%r8, %r14		// q
	mov	%r9, %r15		// p
	mov	16(%rsp), %rax		// r (after pushes + sub, original stack+8 is now 16(%rsp))
	mov	%rax, %rbx		// r pointer

	// s = A^T * r  (s size m)
	// for i=0..m-1: s[i] = sum_{j=0..n-1} A[j*m + i] * r[j]
	xor	%ecx, %ecx		// i = 0
.L_s_loop:
	cmp	%r10, %rcx
	jge	.L_s_done
	xorpd	%xmm0, %xmm0		// acc = 0.0
	xor	%eax, %eax		// j = 0
	// A row stride = m (in doubles)
	// A[j*m + i]  => address = A + (j*m + i)*8
	// We'll use %r8 as base pointer for A rows
	mov	%r12, %r8
.L_s_inner:
	cmp	%r11, %rax
	jge	.L_s_inner_done
	// element A[j*m + i] = [%r8 + %rcx*8] where %r8 = A + j*m*8
	movsd	(%r8,%rcx,8), %xmm1
	mulsd	(%rbx,%rax,8), %xmm1	// r[j]
	addsd	%xmm1, %xmm0
	inc	%rax
	add	%r10, %r8		// next row (advance by m doubles)
	jmp	.L_s_inner
.L_s_inner_done:
	movsd	%xmm0, (%r13,%rcx,8)
	inc	%rcx
	jmp	.L_s_loop
.L_s_done:

	// q = A * p  (q size n)
	// for j=0..n-1: q[j] = sum_{i=0..m-1} A[j*m + i] * p[i]
	xor	%ecx, %ecx		// j = 0
	mov	%r12, %r8		// row pointer
.L_q_loop:
	cmp	%r11, %rcx
	jge	.L_q_done
	xorpd	%xmm0, %xmm0
	xor	%eax, %eax		// i = 0
.L_q_inner:
	cmp	%r10, %rax
	jge	.L_q_inner_done
	movsd	(%r8,%rax,8), %xmm1	// A[j*m + i]
	mulsd	(%r15,%rax,8), %xmm1	// p[i]
	addsd	%xmm1, %xmm0
	inc	%rax
	jmp	.L_q_inner
.L_q_inner_done:
	movsd	%xmm0, (%r14,%rcx,8)
	inc	%rcx
	add	%r10, %r8		// advance to next row (j+1)
	jmp	.L_q_loop
.L_q_done:

	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	bicg, .-bicg
