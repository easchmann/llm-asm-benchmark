.globl fft
.type fft, @function

fft:
	push %rbp
	mov %rsp, %rbp
	sub $16, %rsp		/* allocate 2 local variables */
	
	cmp $1, %rdi
	jne .recursive_case
	
	/* Base case: n == 1, copy x to y */
	movsd (%rdx), %xmm0
	movsd 8(%rdx), %xmm1
	movsd %xmm0, (%rcx)
	movsd %xmm1, 8(%rcx)
	mov %rbp, %rsp
	pop %rbp
	ret
	
.recursive_case:
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbx
	
	mov %rdi, %r12		/* n */
	mov %rsi, %r13		/* tw */
	mov %rdx, %r14		/* x */
	mov %rcx, %r15		/* y */
	
	mov %r12, %r10
	shr $1, %r10		/* n/2 */
	
	/* Allocate arrays:
	   x_even (n/2 complex = n doubles)
	   y_even (n/2 complex = n doubles)
	   x_odd (n/2 complex = n doubles)
	   y_odd (n/2 complex = n doubles)
	   tw_decimated (n/4 complex = n/2 doubles)
	   Total: 4.5n doubles = 36n bytes
	*/
	mov %r12, %rax
	imul $36, %rax
	sub %rax, %rsp
	and $-16, %rsp
	
	mov %rsp, %rbx		/* x_even */
	
	/* Calculate offsets */
	mov %r12, %rax		/* n */
	imul $8, %rax		/* n * 8 bytes */
	
	lea (%rbx, %rax), %r8		/* y_even = x_even + n*8 */
	lea (%rbx, %rax, 2), %r9	/* x_odd = x_even + 2n*8 */
	lea (%r8, %rax, 2), %r11	/* y_odd = y_even + 2n*8 */
	lea (%r11, %rax), %rax		/* rax = y_odd + n*8 = tw_dec */
	mov %rax, -8(%rbp)		/* save tw_dec pointer */
	
	/* Fill x_even and x_odd with even/odd indexed elements */
	xor %rcx, %rcx
.fill_loop:
	cmp %r10, %rcx
	jge .fill_done
	
	/* x_even[rcx] = x[2*rcx] */
	mov %rcx, %rdx
	shl $1, %rdx		/* 2*rcx */
	movsd (%r14, %rdx, 8), %xmm0
	movsd 8(%r14, %rdx, 8), %xmm1
	movsd %xmm0, (%rbx, %rcx, 8)
	movsd %xmm1, 8(%rbx, %rcx, 8)
	
	/* x_odd[rcx] = x[2*rcx+1] */
	add $1, %rdx		/* 2*rcx+1 */
	movsd (%r14, %rdx, 8), %xmm0
	movsd 8(%r14, %rdx, 8), %xmm1
	movsd %xmm0, (%r9, %rcx, 8)
	movsd %xmm1, 8(%r9, %rcx, 8)
	
	add $1, %rcx
	jmp .fill_loop
	
.fill_done:
	/* Decimate twiddle factors: tw_decimated[k] = tw[2*k] */
	mov -8(%rbp), %rax		/* get tw_dec pointer */
	
	xor %rdx, %rdx
.decimate_loop:
	cmp %r10, %rdx
	jge .decimate_done
	
	mov %rdx, %rcx
	shl $1, %rcx		/* 2*k */
	movsd (%r13, %rcx, 8), %xmm0
	movsd 8(%r13, %rcx, 8), %xmm1
	movsd %xmm0, (%rax, %rdx, 8)
	movsd %xmm1, 8(%rax, %rdx, 8)
	
	add $1, %rdx
	jmp .decimate_loop
	
.decimate_done:
	/* Recursive calls */
	mov %r10, %rdi
	mov -8(%rbp), %rsi		/* tw_decimated */
	mov %rbx, %rdx		/* x_even */
	mov %r8, %rcx		/* y_even */
	call fft
	
	mov %r10, %rdi
	mov -8(%rbp), %rsi		/* tw_decimated */
	mov %r9, %rdx		/* x_odd */
	mov %r11, %rcx		/* y_odd */
	call fft
	
	/* Combine: y[k] = y_even[k] + W^k * y_odd[k] */
	xor %rcx, %rcx
.combine_loop:
	cmp %r10, %rcx
	jge .combine_done
	
	mov %rcx, %rdx
	shl $1, %rdx		/* 2*k */
	
	/* Load twiddle factor tw[k] */
	movsd (%r13, %rdx, 8), %xmm0
	movsd 8(%r13, %rdx, 8), %xmm1
	
	/* Load y_odd[k] */
	movsd (%r11, %rdx, 8), %xmm2
	movsd 8(%r11, %rdx, 8), %xmm3
	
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
	movsd (%r8, %rdx, 8), %xmm6
	movsd 8(%r8, %rdx, 8), %xmm7
	
	/* y[k] = y_even[k] + product */
	addsd %xmm4, %xmm6
	addsd %xmm5, %xmm7
	movsd %xmm6, (%r15, %rdx, 8)
	movsd %xmm7, 8(%r15, %rdx, 8)
	
	/* y[k+n/2] = y_even[k] - product */
	movsd (%r8, %rdx, 8), %xmm6
	movsd 8(%r8, %rdx, 8), %xmm7
	subsd %xmm4, %xmm6
	subsd %xmm5, %xmm7
	
	mov %rcx, %rsi
	add %r10, %rsi
	shl $1, %rsi
	movsd %xmm6, (%r15, %rsi, 8)
	movsd %xmm7, 8(%r15, %rsi, 8)
	
	add $1, %rcx
	jmp .combine_loop
	
.combine_done:
	pop %rbx
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	mov %rbp, %rsp
	pop %rbp
	ret
