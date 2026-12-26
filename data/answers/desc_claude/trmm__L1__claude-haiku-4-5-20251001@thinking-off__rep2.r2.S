/*
 * x86-64 assembly implementation of trmm
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = m
 *   rsi = n
 *   xmm0 = alpha (double)
 *   rdx = A (pointer)
 *   rcx = B (pointer)
 */

.globl trmm
.text
trmm:
	push %rbp
	mov %rsp, %rbp
	
	/* Save callee-saved registers */
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	/* Align stack to 16 bytes (after all pushes: 6 * 8 = 48 bytes, already 16-byte aligned) */
	sub $8, %rsp              /* Make room for local: alpha */
	
	/* Save arguments in callee-saved registers */
	mov %rdi, %r12           /* m */
	mov %rsi, %r13           /* n */
	movsd %xmm0, 0(%rsp)     /* alpha on stack */
	mov %rdx, %r14           /* A */
	mov %rcx, %r15           /* B */
	
	/* Check for early exit (m < 1 or n < 1) */
	cmp $1, %r12
	jl .trmm_done
	cmp $1, %r13
	jl .trmm_done
	
	/* Loop over rows i of B (from 0 to m-1) */
	xor %r8, %r8             /* i = 0 */
.trmm_row_loop:
	cmp %r12, %r8
	jge .trmm_done
	
	/* Loop over columns j of B (from 0 to n-1) */
	xor %r9, %r9             /* j = 0 */
.trmm_col_loop:
	cmp %r13, %r9
	jge .trmm_next_row
	
	/* Compute B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]) */
	
	/* Load B[i][j] */
	mov %r8, %rax
	imul %r13, %rax          /* i * n */
	add %r9, %rax            /* + j */
	movsd (%r15, %rax, 8), %xmm1   /* xmm1 = B[i][j] */
	
	/* Compute sum_{k=i+1}^{m-1} A[k][i] * B[k][j] */
	xorpd %xmm2, %xmm2      /* xmm2 = 0.0 (accumulator) */
	
	/* Check if i+1 < m (if not, skip sum loop) */
	mov %r8, %r10
	add $1, %r10             /* r10 = i + 1 */
	cmp %r12, %r10
	jge .trmm_sum_done
	
.trmm_sum_loop:
	cmp %r12, %r10
	jge .trmm_sum_done
	
	/* Load A[k][i] */
	mov %r10, %rax
	imul %r12, %rax          /* k * m */
	add %r8, %rax            /* + i */
	movsd (%r14, %rax, 8), %xmm3   /* xmm3 = A[k][i] */
	
	/* Load B[k][j] */
	mov %r10, %rax
	imul %r13, %rax          /* k * n */
	add %r9, %rax            /* + j */
	movsd (%r15, %rax, 8), %xmm4   /* xmm4 = B[k][j] */
	
	/* Accumulate A[k][i] * B[k][j] */
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	inc %r10
	jmp .trmm_sum_loop
	
.trmm_sum_done:
	/* xmm2 now contains the sum */
	/* Add B[i][j] to the sum */
	addsd %xmm1, %xmm2
	
	/* Multiply by alpha */
	movsd 0(%rsp), %xmm0     /* Load alpha from stack */
	mulsd %xmm0, %xmm2
	
	/* Store result back to B[i][j] */
	mov %r8, %rax
	imul %r13, %rax          /* i * n */
	add %r9, %rax            /* + j */
	movsd %xmm2, (%r15, %rax, 8)
	
	inc %r9
	jmp .trmm_col_loop
	
.trmm_next_row:
	inc %r8
	jmp .trmm_row_loop
	
.trmm_done:
	add $8, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
