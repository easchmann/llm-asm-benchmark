.globl mm3

.text
mm3:
	# Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# Stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
	
	push %rbp
	mov %rsp, %rbp
	
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Save arguments in callee-saved registers
	mov %rdi, %r12            # ni
	mov %rsi, %r13            # nj
	mov %rdx, %r14            # nk
	mov %rcx, %r15            # nl
	# r8 = nm (already callee-saved)
	mov %r9, %rbx             # E
	
	# Load pointers from stack (relative to rbp)
	mov 16(%rbp), %r9         # A
	mov 24(%rbp), %r10        # B
	mov 32(%rbp), %r11        # F
	mov 40(%rbp), %rax        # C
	mov %rax, -8(%rbp)        # save C
	mov 48(%rbp), %rax        # D
	mov %rax, -16(%rbp)       # save D
	mov 56(%rbp), %rax        # G
	mov %rax, -24(%rbp)       # save G
	
	# Compute E = A*B
	xor %r10d, %r10d          # i=0
.lei:
	cmp %r12d, %r10d
	jge .lei_done
	
	xor %r11d, %r11d          # j=0
.lej:
	cmp %r13d, %r11d
	jge .lei_inc
	
	pxor %xmm0, %xmm0
	xor %ecx, %ecx            # k=0
.lek:
	cmp %r14d, %ecx
	jge .les
	
	# E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
	mov %r10d, %eax
	imul %r14d, %eax
	add %ecx, %eax
	movsd (%r9,%rax,8), %xmm1
	
	mov %ecx, %eax
	imul %r13d, %eax
	add %r11d, %eax
	mov 24(%rbp), %rsi        # reload B pointer
	movsd (%rsi,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %ecx
	jmp .lek
	
.les:
	mov %r10d, %eax
	imul %r13d, %eax
	add %r11d, %eax
	movsd %xmm0, (%rbx,%rax,8)
	
	inc %r11d
	jmp .lej
	
.lei_inc:
	inc %r10d
	jmp .lei
.lei_done:
	
	# Compute F = C*D
	xor %r10d, %r10d          # i=0
.lfi:
	cmp %r13d, %r10d
	jge .lfi_done
	
	xor %r11d, %r11d          # j=0
.lfj:
	cmp %r15d, %r11d
	jge .lfi_inc
	
	pxor %xmm0, %xmm0
	xor %ecx, %ecx            # k=0
.lfk:
	cmp %r8d, %ecx
	jge .lfs
	
	# F[i*nl+j] += C[i*nm+k] * D[k*nl+j]
	mov %r10d, %eax
	imul %r8d, %eax
	add %ecx, %eax
	mov -8(%rbp), %rsi        # C
	movsd (%rsi,%rax,8), %xmm1
	
	mov %ecx, %eax
	imul %r15d, %eax
	add %r11d, %eax
	mov -16(%rbp), %rsi       # D
	movsd (%rsi,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %ecx
	jmp .lfk
	
.lfs:
	mov %r10d, %eax
	imul %r15d, %eax
	add %r11d, %eax
	mov 32(%rbp), %rsi        # F
	movsd %xmm0, (%rsi,%rax,8)
	
	inc %r11d
	jmp .lfj
	
.lfi_inc:
	inc %r10d
	jmp .lfi
.lfi_done:
	
	# Compute G = E*F
	xor %r10d, %r10d          # i=0
.lgi:
	cmp %r12d, %r10d
	jge .lgi_done
	
	xor %r11d, %r11d          # j=0
.lgj:
	cmp %r15d, %r11d
	jge .lgi_inc
	
	pxor %xmm0, %xmm0
	xor %ecx, %ecx            # k=0
.lgk:
	cmp %r13d, %ecx
	jge .lgs
	
	# G[i*nl+j] += E[i*nj+k] * F[k*nl+j]
	mov %r10d, %eax
	imul %r13d, %eax
	add %ecx, %eax
	movsd (%rbx,%rax,8), %xmm1
	
	mov %ecx, %eax
	imul %r15d, %eax
	add %r11d, %eax
	mov 32(%rbp), %rsi        # F
	movsd (%rsi,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %ecx
	jmp .lgk
	
.lgs:
	mov %r10d, %eax
	imul %r15d, %eax
	add %r11d, %eax
	mov -24(%rbp), %rsi       # G
	movsd %xmm0, (%rsi,%rax,8)
	
	inc %r11d
	jmp .lgj
	
.lgi_inc:
	inc %r10d
	jmp .lgi
.lgi_done:
	
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
