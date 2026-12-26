	.text
	.globl bicg
	.type bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V x86-64 calling convention:
	# arg0 (rdi): m
	# arg1 (rsi): n
	# arg2 (rdx): A
	# arg3 (rcx): s
	# arg4 (r8):  q
	# arg5 (r9):  p
	# arg6:       r (7th argument, on stack at [rsp+8])

	# Prologue
	push    %rbp
	mov     %rsp, %rbp
	push    %rbx
	push    %r12
	push    %r13
	push    %r14
	push    %r15
	# Save all arguments to callee-saved registers
	mov     %rdi, %r12    # r12 = m
	mov     %rsi, %r13    # r13 = n
	mov     %rdx, %r14    # r14 = A
	mov     %rcx, %r15    # r15 = s
	mov     %r8,  %rbx    # rbx = q
	mov     %r9,  %r10    # r10 = p
	mov     8(%rsp), %r11 # r11 = r (7th arg on stack)

	# Initialize s[0..m-1] = 0.0
	mov     $0.0, %xmm0       # constant 0.0
	cmp     $0, %r12
	jle     .Ls_init_done      # if m <= 0, skip (shouldn't happen but safe)
	
	mov     %r12, %rax         # rax = m for loop
	shr     $3, %rax           # rax = m / 8
	je      .Ls_init_tail
	mov     %r12, %rcx
	shr     $3, %rcx           # rcx = m / 8 (iterations of 8)
	
.Ls_init_vec:
	# Store 8 zeros at a time using xmm (4 doubles per xmm, so 2 stores per iteration of 8)
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	movsd   %xmm0, (%r15)
	add     $8, %r15
	dec     %rcx
	jnz     .Ls_init_vec

.Ls_init_tail:
	# Handle remaining m % 8 elements
	mov     %r12, %rax
	and     $7, %rax           # rax = m % 8
	jz      .Ls_init_done

.Ls_init_tail_loop:
	movsd   %xmm0, (%r15)
	add     $8, %r15
	dec     %rax
	jnz     .Ls_init_tail_loop

.Ls_init_done:
	# Main outer loop: for i = 0 to n-1
	mov     $0, %rax           # i = 0

.Louter_loop:
	cmp     %rax, %r13
	jge     .Louter_end

	# q[i] = 0.0
	movsd   %xmm0, (%rbx,%rax,8)

	# Load r[i] into xmm5
	lea     (%r11,%rax,8), %rdi   # &r[i]
	movsd   (%rdi), %xmm5         # xmm5 = r[i]

	# Load pointer to A[i*m]
	mov     %rax, %rcx
	imul    %r12, %rcx           # rcx = i * m
	shl     $3, %rcx              # rcx = i * m * 8
	lea     (%r14,%rcx), %rsi    # rsi = &A[i*m]

	# Inner loop: for j = 0 to m-1
	mov     $0, %rcx             # j = 0

.Linner_loop:
	cmp     %rcx, %r12
	jge     .Linner_end

	# j is in rcx
	# A[i*m + j] = *(rsi + rcx*8)
	# p[j] = *(p_base + rcx*8), p is in r10
	# s[j] = *(s_base + rcx*8), s is in r15

	# Load A[i*m+j]
	movsd   (%rsi,%rcx,8), %xmm0   # xmm0 = A[i*m+j]
	# Load p[j]
	movsd   (%r10,%rcx,8), %xmm1   # xmm1 = p[j]

	# s[j] += r[i] * A[i*m+j]
	mulsd   %xmm5, %xmm0         # xmm0 = r[i] * A[i*m+j]
	movsd   (%r15,%rcx,8), %xmm2  # xmm2 = s[j]
	addsd   %xmm0, %xmm2         # xmm2 = s[j] + r[i] * A[i*m+j]
	movsd   %xmm2, (%r15,%rcx,8)  # s[j] = updated

	# q[i] += A[i*m+j] * p[j]
	# Need to reload A[i*m+j] since xmm0 was overwritten
	movsd   (%rsi,%rcx,8), %xmm3   # xmm3 = A[i*m+j]
	mulsd   %xmm1, %xmm3         # xmm3 = A[i*m+j] * p[j]
	movsd   (%rbx,%rax,8), %xmm4  # xmm4 = q[i]
	addsd   %xmm3, %xmm4         # xmm4 = q[i] + A[i*m+j] * p[j]
	movsd   %xmm4, (%rbx,%rax,8)  # q[i] = updated

	incl    %rcx
	jmp     .Linner_loop

.Linner_end:
	incl    %rax
	jmp     .Louter_loop

.Louter_end:
	# Epilogue
	leave
	ret

	.size bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
