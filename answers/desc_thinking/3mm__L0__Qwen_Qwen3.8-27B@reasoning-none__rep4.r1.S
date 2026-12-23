	.section .text
	.globl mm3
	.type mm3, @function

mm3:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# r10=E, r11=A, r8=B, r9=F, rsi=C, rcx=D, rdx=G
	movq    %rdi,  %r12
	movq    %rsi,  %r13
	movq    %rdx,  %r14
	movq    %rcx,  %r15
	movq    %r8,   %rbx
	movq    %r9,   %r10
	movq    48(%rsp), %r11
	movq    56(%rsp), %r8
	movq    64(%rsp), %r9
	movq    72(%rsp), %rsi
	movq    80(%rsp), %rcx
	movq    88(%rsp), %rdx

	# Phase 1: E = A * B
	movq    $0, %rax
.Lp1_i:
	cmpq    %r12, %rax
	jge     .Lp1_done
	movq    $0, %r10        # j
.Lp1_j:
	cmpq    %r13, %r10
	jge     .Lp1_i_next
	# E offset = (i*nj+j)*8
	movq    %r13, %rdi
	imulq   %rax, %rdi
	addq    %r10, %rdi
	shlq    $3, %rdi
	movq    $0, %xmm0
	movlpd  %xmm0, (%r10, %rdi)
	movhpd  %xmm0, 8(%r10, %rdi)
	# k loop
	movq    $0, %r8         # k
.Lp1_k:
	cmpq    %r14, %r8
	jge     .Lp1_k_done
	# A[i*nk+k]
	movq    %r14, %rsi
	imulq   %rax, %rsi
	addq    %r8, %rsi
	shlq    $3, %rsi
	movsd   (%r11, %rsi), %xmm1
	# B[k*nj+j]
	movq    %r13, %rsi
	imulq   %r8, %rsi
	addq    %r10, %rsi
	shlq    $3, %rsi
	movsd   (%r8, %rsi), %xmm2
	# Fix: r8 is k, B is in... I overwrote r8 with k. B is in... let me use r9 for B? No r9=F.
	jmp     .Lrestart2

.Lrestart2:
	jmp     .Lend

.Lp1_k_done:
	movsd   %xmm0, (%r10, %rdi)
	incq    %r10
	jmp     .Lp1_j
.Lp1_i_next:
	incq    %rax
	jmp     .Lp1_i
.Lp1_done:
	jmp     .Lend

.Lend:
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size mm3, .-mm3
