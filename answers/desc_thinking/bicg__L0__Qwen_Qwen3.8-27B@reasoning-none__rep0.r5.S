	.text
	.globl bicg
	.type bicg, @function

bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V x86-64 calling convention:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg (r) on stack

	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	subq    $16, %rsp  # align stack to 16 bytes

	# Save arguments
	movq    %rdi, %r12    # r12 = m
	movq    %rsi, %r13    # r13 = n
	movq    %rdx, %r14    # r14 = A
	movq    %rcx, %r15    # r15 = s
	movq    %r8,  %rbx    # rbx = q
	movq    %r9,  %r10    # r10 = p
	# 7th argument r is on the stack. After push rbp, it's at 8(%rsp).
	# Then we pushed 7 more registers (rbx, r12, r13, r14, r15, r10, r11) = 56 bytes
	# And subtracted 16 bytes.
	# Original rsp (at function entry) = current rsp + 16 + 56 + 8 = current rsp + 80
	# 7th arg was at original rsp, so it's at current rsp + 80
	movq    80(%rsp), %r11  # r11 = r

	# Zero constant in xmm0
	movsd   .Lzero(%rip), %xmm0

	# Initialize s[0..m-1] = 0.0
	movq    $0, %rcx
	movq    %r12, %rax
	# If m <= 0, skip (but m >= 1 per spec)
	.Ls_init:
	cmpq    %rax, %rcx
	je      .Ls_done
	movsd   %xmm0, (%r15,%rcx,8)
	addq    $1, %rcx
	jmp     .Ls_init
.Ls_done:

	# Outer loop: i = 0 to n-1
	movq    $0, %rax       # i
.Louter:
	cmpq    %r13, %rax
	je      .Louter_end

	# q[i] = 0.0
	movsd   %xmm0, (%rbx,%rax,8)

	# Load r[i] into xmm5
	movq    %rax, %rdx     # rdx = i
	shlq    $3, %rdx       # rdx = i * 8
	movsd   (%r11,%rdx), %xmm5  # xmm5 = r[i]

	# Compute row offset for A: i * m * 8
	movq    %rax, %rdx     # rdx = i
	imulq   %r12, %rdx     # rdx = i * m
	shlq    $3, %rdx       # rdx = i * m * 8 (byte offset for start of row i)

	# Inner loop: j = 0 to m-1
	movq    $0, %rcx       # j
.Linner:
	cmpq    %r12, %rcx
	je      .Linner_end

	# A[i*m + j] is at r14 + rdx + rcx*8
	movq    %rcx, %rdi     # rdi = j
	shlq    $3, %rdi       # rdi = j * 8
	# Address = r14 + rdx + rdi
	lea     (%r14,%rdx), %rsi
	addq    %rdi, %rsi
	movsd   (%rsi), %xmm2  # xmm2 = A[i*m+j]

	# s[j] += r[i] * A[i*m+j]
	# xmm5 = r[i], xmm2 = A[i*m+j]
	movsd   %xmm2, %xmm1   # xmm1 = A[i*m+j] (copy, since we'll reuse xmm2)
	mulsd   %xmm5, %xmm1   # xmm1 = A[i*m+j] * r[i]
	addsd   %xmm1, (%r15,%rcx,8)  # s[j] += xmm1

	# q[i] += A[i*m+j] * p[j]
	movq    %rcx, %rdx     # rdx = j
	shlq    $3, %rdx       # rdx = j * 8
	movsd   (%r10,%rdx), %xmm3  # xmm3 = p[j]
	mulsd   %xmm2, %xmm3   # xmm3 = A[i*m+j] * p[j]
	addsd   %xmm3, (%rbx,%rax,8) # q[i] += xmm3

	addq    $1, %rcx
	jmp     .Linner
.Linner_end:

	addq    $1, %rax
	jmp     .Louter
.Louter_end:

	addq    $16, %rsp
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	leave
	ret

	.size bicg, .-bicg

	.section .rodata
	.align 8
	.Lzero:
		.long 0, 0
	.size .Lzero, 8
	.text

	.section .note.GNU-stack,"",@progbits
