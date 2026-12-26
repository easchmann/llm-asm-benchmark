.globl mm3

.text
mm3:
	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
	# Stack at entry (after call): return_addr at 0, then args at 8,16,24,32,40,48
	# A=8, B=16, F=24, C=32, D=40, G=48 (relative to rsp at entry)
	
	push %rbp
	mov %rsp, %rbp
	
	# Now stack is: ...|old_rbp|return_addr, so args are at 16,24,32,40,48,56 relative to rbp
	
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Preserve arguments in callee-saved regs
	mov %rdi, %r12            # ni
	mov %rsi, %r13            # nj
	mov %rdx, %r14            # nk
	mov %rcx, %r15            # nl
	# r8 = nm (already there)
	mov %r9, %rbx             # E
	
	# Load other pointers
	mov 16(%rbp), %r9         # A
	mov 24(%rbp), %r10        # B
	mov 32(%rbp), %r11        # F
	mov 40(%rbp), %rax        # C
	push %rax                  # save C on stack
	
	mov 48(%rbp), %rax        # D
	push %rax                  # save D on stack
	
	mov 56(%rbp), %rax        # G
	push %rax                  # save G on stack
	
	# Registers: r12=ni, r13=nj, r14=nk, r15=nl, r8=nm, r9=A, r10=B, r11=F, rbx=E
	# Stack: ...|C|D|G|
	
	# Compute E = A*B
	xor %eax, %eax
.lei:
	cmp %r12d, %eax
	jge .lei_done
	
	xor %ecx, %ecx
.lej:
	cmp %r13d, %ecx
	jge .lei_inc
	
	pxor %xmm0, %xmm0
	xor %edx, %edx
.lek:
	cmp %r14d, %edx
	jge .les
	
	mov %eax, %esi
	imul %r14d, %esi
	add %edx, %esi
	movsd (%r9,%rsi,8), %xmm1
	
	mov %edx, %esi
	imul %r13d, %esi
	add %ecx, %esi
	movsd (%r10,%rsi,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %edx
	jmp .lek
	
.les:
	mov %eax, %esi
	imul %r13d, %esi
	add %ecx, %esi
	movsd %xmm0, (%rbx,%rsi,8)
	
	inc %ecx
	jmp .lej
	
.lei_inc:
	inc %eax
	jmp .lei
.lei_done:
	
	# Compute F = C*D
	mov 24(%rsp), %r9         # C
	mov 16(%rsp), %r10        # D
	
	xor %eax, %eax
.lfi:
	cmp %r13d, %eax
	jge .lfi_done
	
	xor %ecx, %ecx
.lfj:
	cmp %r15d, %ecx
	jge .lfi_inc
	
	pxor %xmm0, %xmm0
	xor %edx, %edx
.lfk:
	cmp %r8d, %edx
	jge .lfs
	
	mov %eax, %esi
	imul %r8d, %esi
	add %edx, %esi
	movsd (%r9,%rsi,8), %xmm1
	
	mov %edx, %esi
	imul %r15d, %esi
	add %ecx, %esi
	movsd (%r10,%rsi,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %edx
	jmp .lfk
	
.lfs:
	mov %eax, %esi
	imul %r15d, %esi
	add %ecx, %esi
	movsd %xmm0, (%r11,%rsi,8)
	
	inc %ecx
	jmp .lfj
	
.lfi_inc:
	inc %eax
	jmp .lfi
.lfi_done:
	
	# Compute G = E*F
	mov 8(%rsp), %r9          # G
	
	xor %eax, %eax
.lgi:
	cmp %r12d, %eax
	jge .lgi_done
	
	xor %ecx, %ecx
.lgj:
	cmp %r15d, %ecx
	jge .lgi_inc
	
	pxor %xmm0, %xmm0
	xor %edx, %edx
.lgk:
	cmp %r13d, %edx
	jge .lgs
	
	mov %eax, %esi
	imul %r13d, %esi
	add %edx, %esi
	movsd (%rbx,%rsi,8), %xmm1
	
	mov %edx, %esi
	imul %r15d, %esi
	add %ecx, %esi
	movsd (%r11,%rsi,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	inc %edx
	jmp .lgk
	
.lgs:
	mov %eax, %esi
	imul %r15d, %esi
	add %ecx, %esi
	movsd %xmm0, (%r9,%rsi,8)
	
	inc %ecx
	jmp .lgj
	
.lgi_inc:
	inc %eax
	jmp .lgi
.lgi_done:
	
	add $24, %rsp
	
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
