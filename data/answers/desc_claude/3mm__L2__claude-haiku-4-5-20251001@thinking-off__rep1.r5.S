.globl mm3

.text
mm3:
	# Arguments (System V AMD64 ABI):
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# Stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
	
	push %rbp
	mov %rsp, %rbp
	
	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	sub $48, %rsp              # Local space for variables
	
	# Save all parameters in local space
	mov %rdi, -8(%rbp)         # ni
	mov %rsi, -16(%rbp)        # nj
	mov %rdx, -24(%rbp)        # nk
	mov %rcx, -32(%rbp)        # nl
	mov %r8, -40(%rbp)         # nm
	mov %r9, -48(%rbp)         # E
	
	# Load pointers from stack (relative to rbp)
	# After push rbp, push rbx, r12, r13, r14, r15 (40 bytes), arguments start at 16(%rbp)
	mov 16(%rbp), %r12         # A
	mov 24(%rbp), %r13         # B
	mov 32(%rbp), %r14         # F
	mov 40(%rbp), %r15         # C
	mov 48(%rbp), %rbx         # D
	mov 56(%rbp), %r10         # G
	
	mov %r10, -56(%rbp)        # Save G
	
	# Compute E = A*B
	xor %r10d, %r10d           # i=0
.lei:
	cmp -8(%rbp), %r10d
	jge .lei_done
	
	xor %r11d, %r11d           # j=0
.lej:
	cmp -16(%rbp), %r11d
	jge .lei_inc
	
	pxor %xmm0, %xmm0
	xor %ecx, %ecx             # k=0
.lek:
	cmp -24(%rbp), %ecx
	jge .les
	
	# E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
	mov %r10d, %eax
	imul -24(%rbp), %eax
	add %ecx, %eax
	movsd (%r12,%rax,8), %xmm1
	
	mov %ecx, %eax
	imul -16(%rbp), %eax
	add %r11d, %eax
	movsd (%r13,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %ecx
	jmp .lek
	
.les:
	mov %r10d, %eax
	imul -16(%rbp), %eax
	add %r11d, %eax
	mov -48(%rbp), %rsi        # E
	movsd %xmm0, (%rsi,%rax,8)
	
	inc %r11d
	jmp .lej
	
.lei_inc:
	inc %r10d
	jmp .lei
.lei_done:
	
	# Compute F = C*D
	xor %r10d, %r10d           # i=0
.lfi:
	cmp -16(%rbp), %r10d
	jge .lfi_done
	
	xor %r11d, %r11d           # j=0
.lfj:
	cmp -32(%rbp), %r11d
	jge .lfi_inc
	
	pxor %xmm0, %xmm0
	xor %ecx, %ecx             # k=0
.lfk:
	cmp -40(%rbp), %ecx
	jge .lfs
	
	# F[i*nl+j] += C[i*nm+k] * D[k*nl+j]
	mov %r10d, %eax
	imul -40(%rbp), %eax
	add %ecx, %eax
	movsd (%r15,%rax,8), %xmm1
	
	mov %ecx, %eax
	imul -32(%rbp), %eax
	add %r11d, %eax
	movsd (%rbx,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %ecx
	jmp .lfk
	
.lfs:
	mov %r10d, %eax
	imul -32(%rbp), %eax
	add %r11d, %eax
	movsd %xmm0, (%r14,%rax,8)
	
	inc %r11d
	jmp .lfj
	
.lfi_inc:
	inc %r10d
	jmp .lfi
.lfi_done:
	
	# Compute G = E*F
	xor %r10d, %r10d           # i=0
.lgi:
	cmp -8(%rbp), %r10d
	jge .lgi_done
	
	xor %r11d, %r11d           # j=0
.lgj:
	cmp -32(%rbp), %r11d
	jge .lgi_inc
	
	pxor %xmm0, %xmm0
	xor %ecx, %ecx             # k=0
.lgk:
	cmp -16(%rbp), %ecx
	jge .lgs
	
	# G[i*nl+j] += E[i*nj+k] * F[k*nl+j]
	mov %r10d, %eax
	imul -16(%rbp), %eax
	add %ecx, %eax
	mov -48(%rbp), %rsi        # E
	movsd (%rsi,%rax,8), %xmm1
	
	mov %ecx, %eax
	imul -32(%rbp), %eax
	add %r11d, %eax
	movsd (%r14,%rax,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %ecx
	jmp .lgk
	
.lgs:
	mov %r10d, %eax
	imul -32(%rbp), %eax
	add %r11d, %eax
	mov -56(%rbp), %rsi        # G
	movsd %xmm0, (%rsi,%rax,8)
	
	inc %r11d
	jmp .lgj
	
.lgi_inc:
	inc %r10d
	jmp .lgi
.lgi_done:
	
	mov %rbp, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
