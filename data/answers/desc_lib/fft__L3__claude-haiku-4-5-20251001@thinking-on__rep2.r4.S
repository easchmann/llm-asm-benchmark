.globl fft
.type fft, @function

fft:
	push %rbp
	mov %rsp, %rbp
	
	cmp $1, %rdi
	jne .recursive_case
	
	/* Base case: n == 1, copy x to y */
	movsd (%rdx), %xmm0
	movsd %xmm0, (%rcx)
	movsd 8(%rdx), %xmm0
	movsd %xmm0, 8(%rcx)
	pop %rbp
	ret
	
.recursive_case:
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbx
	sub $32, %rsp
	
	mov %rdi, %r12		/* n */
	mov %rsi, %r13		/* tw */
	mov %rdx, %r14		/* x */
	mov %rcx, %r15		/* y */
	
	mov %r12, %r10
	shr $1, %r10		/* n/2 */
	
	/* Allocate temporary arrays on stack */
	mov %r10, %rax
	shr $1, %rcx		/* rcx = n/4 (decimated twiddle factors count) */
	push %rcx		/* save n/4 for later */
	imul $80, %rax		/* arrays + decimated tw: 4*n/2*8 + n/4*16 bytes */
	sub %rax, %rsp
	and $-16, %rsp
	
	mov %rsp, %rbx		/* x_even */
	mov %r10, %rax
	shl $4, %rax		/* rax = (n/2) * 16 */
	lea (%rbx, %rax), %r8    /* y_even = rbx + rax */
	lea (%rbx, %rax, 2), %r9 /* x_odd = rbx + rax*2 */
	lea (%r8, %rax, 2), %r11 /* y_odd = r8 + rax*2 */
	lea (%r11, %rax), %rax   /* tw_decimated at end of arrays */
	
	/* Fill x_even and x_odd with even/odd indexed elements */
	xor %rcx, %rcx
.fill_loop:
	cmp %r10, %rcx
	jge .fill_done
	
	mov %rcx, %rdx
	shl $2, %rdx		/* 4*j */
	movsd (%r14,%rdx,8), %xmm0
	movsd 8(%r14,%rdx,8), %xmm1
	mov %rcx, %rsi
	shl $1, %rsi		/* 2*j */
	movsd %xmm0, (%rbx,%rsi,8)
	movsd %xmm1, 8(%rbx,%rsi,8)
	
	add $2, %rdx
	movsd (%r14,%rdx,8), %xmm0
	movsd 8(%r14,%rdx,8), %xmm1
	movsd %xmm0, (%r9,%rsi,8)
	movsd %xmm1, 8(%r9,%rsi,8)
	
	add $1, %rcx
	jmp .fill_loop
	
.fill_done:
	/* Decimate twiddle factors: tw_decimated[k] = tw[2*k] */
	mov 8(%rbp), %rcx	/* get n/4 from stack */
	cmp $0, %rcx
	je .decimate_done
	
	xor %rdx, %rdx
.decimate_loop:
	cmp %rcx, %rdx
	jge .decimate_done
	
	mov %rdx, %rsi
	shl $2, %rsi		/* 4*k for reading tw[2*k] */
	movsd (%r13,%rsi,8), %xmm0
	movsd 8(%r13,%rsi,8), %xmm1
	
	mov %rdx, %rsi
	shl $1, %rsi		/* 2*k for writing */
	movsd %xmm0, (%rax,%rsi,8)
	movsd %xmm1, 8(%rax,%rsi,8)
	
	add $1, %rdx
	jmp .decimate_loop
	
.decimate_done:
	/* Recursive calls: fft(n/2, tw_decimated, x_even/x_odd, y_even/y_odd) */
	mov %r10, %rdi
	mov %rax, %rsi		/* use decimated tw */
	mov %rbx, %rdx
	mov %r8, %rcx
	call fft
	
	mov %r10, %rdi
	mov %rax, %rsi		/* use decimated tw */
	mov %r9, %rdx
	mov %r11, %rcx
	call fft
	
	/* Combine: y[k] = y_even[k] + W^k * y_odd[k] */
	xor %rcx, %rcx
.combine_loop:
	cmp %r10, %rcx
	jge .combine_done
	
	mov %rcx, %rdx
	shl $1, %rdx		/* 2*k */
	
	/* Load twiddle factor tw[k] */
	movsd (%r13,%rdx,8), %xmm0
	movsd 8(%r13,%rdx,8), %xmm1
	
	/* Load y_odd[k] */
	movsd (%r11,%rdx,8), %xmm2
	movsd 8(%r11,%rdx,8), %xmm3
	
	/* Complex multiply: (xmm2 + i*xmm3) * (xmm0 + i*xmm1) */
	movsd %xmm2, %xmm4
	mulsd %xmm0, %xmm4
	movsd %xmm3, %xmm5
	mulsd %xmm1, %xmm5
	subsd %xmm5, %xmm4	/* real part */
	
	movsd %xmm2, %xmm5
	mulsd %xmm1, %xmm5
	movsd %xmm3, %xmm6
	mulsd %xmm0, %xmm6
	addsd %xmm6, %xmm5	/* imag part */
	
	/* Load y_even[k] */
	movsd (%r8,%rdx,8), %xmm6
	movsd 8(%r8,%rdx,8), %xmm7
	
	/* y[k] = y_even[k] + product */
	addsd %xmm4, %xmm6
	addsd %xmm5, %xmm7
	movsd %xmm6, (%r15,%rdx,8)
	movsd %xmm7, 8(%r15,%rdx,8)
	
	/* y[k+n/2] = y_even[k] - product */
	movsd (%r8,%rdx,8), %xmm6
	movsd 8(%r8,%rdx,8), %xmm7
	subsd %xmm4, %xmm6
	subsd %xmm5, %xmm7
	
	mov %rcx, %rsi
	add %r10, %rsi
	shl $1, %rsi
	movsd %xmm6, (%r15,%rsi,8)
	movsd %xmm7, 8(%r15,%rsi,8)
	
	add $1, %rcx
	jmp .combine_loop
	
.combine_done:
	lea -40(%rbp), %rsp
	pop %rbx
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	ret
