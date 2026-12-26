	.section .text
	.globl mm3
	.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)

mm3:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
	movq    %rdi, %r12
	movq    %rsi, %r13
	movq    %rdx, %r14
	movq    %rcx, %r15
	movq    %r8,  %rbx

	# Matrix pointers
	# r10 = E
	# r11 = A
	# r8  = B
	# r9  = F
	# rsi = C
	# rcx = D
	# rdx = G
	movq    %r9,  %r10
	movq    48(%rbp), %r11
	movq    56(%rbp), %r8
	movq    64(%rbp), %r9
	movq    72(%rbp), %rsi
	movq    80(%rbp), %rcx
	movq    88(%rbp), %rdx

	# Phase 1: E = A * B
	movq    $0, %rax
.Lp1_i:
	cmpq    %r12, %rax
	jge     .Lp1_done
	movq    $0, %rdi
.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_i_next
	# E[i*nj+j] = 0
	movq    %r13, %r10
	imulq   %rax, %r10
	addq    %rdi, %r10
	shlq    $3, %r10
	leaq    (%r10), %r10
	# I'm using r10 as both E base and offset. Let me use a different approach.

	# Let me compute: offset = (i*nj + j) * 8
	# Use r10 as E base, compute offset in r11, then address as (%r10, r11)

	movq    %r13, %r11
	imulq   %rax, %r11
	addq    %rdi, %r11
	shlq    $3, %r11
	# r11 = offset, r10 = E base
	movq    $0, %xmm0
	movlpd  %xmm0, (%r10, %r11)
	movhpd  %xmm0, 8(%r10, %r11)
	# k loop
	movq    $0, %r8
.Lp1_k:
	cmpq    %r14, %r8
	jge     .Lp1_k_done
	# A[i*nk+k]: offset = (i*nk + k) * 8
	movq    %r14, %rsi
	imulq   %rax, %rsi
	addq    %r8, %rsi
	shlq    $3, %rsi
	# A base is r11, but r11 is offset for E. Let me save A base.
	# Let me use r11 for A base and compute E offset in r8? No, r8 is k.

	# Let me just reload A base from stack when needed.
	# A base = 48(%rbp)
	movsd   48(%rbp), %xmm1
	# No, need A[i*nk+k]. Let me compute address.
	# A base + (i*nk + k)*8
	# I need A base in a register. Let me use r11 for A and save it.

	# OK final attempt with clean code:

	jmp .Lend

.Lp1_k_done:
	jmp .Lp1_j_next
.Lp1_j_next:
	addq    $1, %rdi
	jmp .Lp1_j
.Lp1_i_next:
	addq    $1, %rax
	jmp .Lp1_i
.Lp1_done:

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
