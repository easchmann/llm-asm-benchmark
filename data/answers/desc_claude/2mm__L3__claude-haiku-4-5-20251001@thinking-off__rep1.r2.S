.globl mm2
.type mm2, @function

mm2:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $24, %rsp

	/* Save alpha and beta on stack */
	movsd %xmm0, -8(%rbp)    /* save alpha */
	movsd %xmm1, -16(%rbp)   /* save beta */

	/* Arguments in registers */
	mov %rdi, %r12           /* r12 = ni */
	mov %rsi, %r13           /* r13 = nj */
	mov %rdx, %r14           /* r14 = nk */
	mov %rcx, %r15           /* r15 = nl */
	mov %r8, %rbx            /* rbx = tmp */
	/* r9 = A (already in r9) */
	/* r10 = B, r11 = C are passed in registers, save them */
	mov 16(%rbp), %r10       /* r10 = B */
	mov 24(%rbp), %r11       /* r11 = C */
	mov 32(%rbp), %rax       /* rax = D */
	mov %rax, -24(%rbp)      /* save D pointer */

	/* Step 1: tmp = alpha * A * B */

	xor %r8, %r8             /* r8 = i = 0 */
.loop_i1:
	cmp %r12, %r8            /* if i >= ni, done with step 1 */
	jge .step2_start
	
	xor %rcx, %rcx           /* rcx = j = 0 */
.loop_j1:
	cmp %r13, %rcx           /* if j >= nj, next i */
	jge .loop_i1_next
	
	/* Compute tmp[i*nj + j] */
	movsd -8(%rbp), %xmm2    /* xmm2 = alpha */
	xorpd %xmm3, %xmm3      /* xmm3 = 0.0 (accumulator) */
	
	xor %rdx, %rdx           /* rdx = k = 0 */
.loop_k1:
	cmp %r14, %rdx           /* if k >= nk, done with k */
	jge .k1_done
	
	/* A[i*nk + k] */
	mov %r8, %rax
	imul %r14, %rax
	add %rdx, %rax
	movsd (%r9, %rax, 8), %xmm4
	
	/* B[k*nj + j] */
	mov %rdx, %rax
	imul %r13, %rax
	add %rcx, %rax
	movsd (%r10, %rax, 8), %xmm5
	
	/* xmm3 += xmm4 * xmm5 */
	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm3
	
	inc %rdx
	jmp .loop_k1
	
.k1_done:
	/* tmp[i*nj + j] = alpha * xmm3 */
	mulsd %xmm2, %xmm3
	mov %r8, %rax
	imul %r13, %rax
	add %rcx, %rax
	movsd %xmm3, (%rbx, %rax, 8)
	
	inc %rcx
	jmp .loop_j1
	
.loop_i1_next:
	inc %r8
	jmp .loop_i1

	/* Step 2: D = beta * D + tmp * C */

.step2_start:
	mov -24(%rbp), %rax      /* rax = D */
	xor %r8, %r8             /* r8 = i = 0 */
.loop_i2:
	cmp %r12, %r8            /* if i >= ni, done */
	jge .done
	
	xor %rcx, %rcx           /* rcx = l = 0 */
.loop_l2:
	cmp %r15, %rcx           /* if l >= nl, next i */
	jge .loop_i2_next
	
	/* Load current D[i*nl + l] */
	mov %r8, %rdx
	imul %r15, %rdx
	add %rcx, %rdx
	movsd (%rax, %rdx, 8), %xmm6
	
	/* Scale by beta */
	movsd -16(%rbp), %xmm7   /* xmm7 = beta */
	mulsd %xmm7, %xmm6
	
	/* Accumulate tmp * C */
	xorpd %xmm3, %xmm3      /* xmm3 = 0.0 */
	xor %rsi, %rsi           /* rsi = j = 0 */
.loop_j2:
	cmp %r13, %rsi           /* if j >= nj, done with j */
	jge .j2_done
	
	/* tmp[i*nj + j] */
	mov %r8, %rdx
	imul %r13, %rdx
	add %rsi, %rdx
	movsd (%rbx, %rdx, 8), %xmm4
	
	/* C[j*nl + l] */
	mov %rsi, %rdx
	imul %r15, %rdx
	add %rcx, %rdx
	movsd (%r11, %rdx, 8), %xmm5
	
	/* xmm3 += xmm4 * xmm5 */
	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm3
	
	inc %rsi
	jmp .loop_j2
	
.j2_done:
	/* D[i*nl + l] = xmm6 + xmm3 */
	addsd %xmm3, %xmm6
	mov %r8, %rdx
	imul %r15, %rdx
	add %rcx, %rdx
	movsd %xmm6, (%rax, %rdx, 8)
	
	inc %rcx
	jmp .loop_l2
	
.loop_i2_next:
	inc %r8
	jmp .loop_i2

.done:
	add $24, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

.size mm2, .-mm2
