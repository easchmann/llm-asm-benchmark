	.text
	.globl trmm
	.type trmm, @function
	.align 16

trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V calling convention:
	# rdi = m
	# rsi = n
	# rdx = alpha (passed in xmm0 for double? No, let's check)
	# Actually, the signature is: void trmm(long m, long n, double alpha, const double *A, double *B)
	# In System V ABI:
	# 1st arg (m): rdi
	# 2nd arg (n): rsi
	# 3rd arg (alpha): xmm0 (since it's a double)
	# 4th arg (A): rdx
	# 5th arg (B): rcx
	#
	# Let's save the arguments.
	push   %rbp
	mov    %rsp, %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r9
	push   %r10
	push   %r11
	push   %r8
	# 9 pushes. rsp is 16-byte aligned at function entry.
	# 9 * 8 = 72 bytes. 72 % 16 = 8. So rsp is misaligned by 8 bytes.
	# We need to align rsp to 16 bytes before using SSE instructions with 16-byte aligned operands.
	# However, we are using unaligned loads (vmovupd), so strict alignment isn't required for data,
	# but the stack frame should be 16-byte aligned per ABI.
	# Let's add one more push to make it 10 pushes (80 bytes, which is 16-byte aligned).
	push   %rax

	# Save arguments
	mov    %rdi, %r14      # r14 = m
	mov    %rsi, %r15      # r15 = n
	vmovsd %xmm0, %xmm6    # xmm6 = alpha
	mov    %rdx, %r13      # r13 = A
	mov    %rcx, %r12      # r12 = B

	# Check if m <= 0
	cmp    $0, %r14
	jle    .Ldone

	# r9 = i
	xor    %r9, %r9

.Li_loop:
	cmp    %r14, %r9
	jge    .Ldone

	# r9 = i
	# Calculate B_i = B + i*n*8
	mov    %r9, %rax
	imul   %r15, %rax      # rax = i * n
	lea    (%r12, %rax, 8), %r11   # r11 = B + i*n*8 (pointer to B[i][0])

	# Calculate base address for column i of A
	# A is m x m, row-major.
	# We need A[k][i] for k = i+1 to m-1.
	# A[k][i] is at A + (k*m + i) * 8
	# The stride in k is m * 8.
	
	mov    %r9, %rax
	lea    (%r13, %rax, 8), %r10   # r10 = A + i*8 (address of A[0][i])
	
	# Compute stride = m * 8
	mov    %r14, %rbx
	imul   $8, %rbx           # rbx = m * 8

	# First valid k is i+1.
	# Address for k=i+1: A + ((i+1)*m + i) * 8 = A + i*8 + m*8 = r10 + rbx
	add    %rbx, %r10        # r10 now points to A[(i+1)][i]

	# Check if k (which is i+1) is < m
	mov    %r9, %r8
	inc    %r8               # r8 = i + 1
	cmp    %r14, %r8
	jge    .Lskip_k

.Lk_loop:
	# r10 points to A[k][i]
	# r8 is k
	movsd  (%r10), %xmm7     # Load A[k][i]

	# Calculate B_k = B + k*n*8
	mov    %r8, %rax
	imul   %r15, %rax        # rax = k * n
	lea    (%r12, %rax, 8), %rax   # rax = B_k (pointer to B[k][0])

	# Now we need to update B_i[j] += A[k][i] * B_k[j] for j = 0 to n-1
	# r11 = B_i
	# rax = B_k
	# xmm7 = A[k][i]

	# Vector loop for j
	xor    %rcx, %rcx        # rcx = j offset in doubles (0, 4, 8...)
	mov    %r15, %rdx        # rdx = n
	shr    $2, %rdx          # rdx = n / 4

.Lvec_loop:
	test   %rdx, %rdx
	jle    .Lvec_done

	# Broadcast A[k][i] to ymm0
	vbroadcastsd %xmm7, %ymm0

	# Load B_k[j:j+3]
	vmovupd (%rax, %rcx, 8), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1

	# Load B_i[j:j+3]
	vmovupd (%r11, %rcx, 8), %ymm2
	vaddpd  %ymm1, %ymm2, %ymm2

	# Store to B_i[j:j+3]
	vmovupd %ymm2, (%r11, %rcx, 8)

	add    $4, %rcx
	dec    %rdx
	jmp    .Lvec_loop

.Lvec_done:
	# Remainder loop
	mov    %r15, %rdx
	and    $3, %rdx          # rdx = n % 4

.Lrem_loop:
	test   %rdx, %rdx
	jle    .Lskip_rem

	movsd  (%rax, %rcx, 8), %xmm1
	vmulsd %xmm7, %xmm1, %xmm1
	movsd  (%r11, %rcx, 8), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	movsd  %xmm2, (%r11, %rcx, 8)

	add    $1, %rcx
	dec    %rdx
	jmp    .Lrem_loop

.Lskip_rem:
	# Next k
	add    %rbx, %r10   # r10 = A[k+1][i]
	inc    %r8
	cmp    %r14, %r8
	jl     .Lk_loop

.Lskip_k:
	# Multiply B_i by alpha
	# r11 = B_i
	xor    %rcx, %rcx
	vbroadcastsd %xmm6, %ymm0

	mov    %r15, %rdx
	shr    $2, %rdx

.Lalpha_vec:
	test   %rdx, %rdx
	jle    .Lalpha_vec_done
	vmovupd (%r11, %rcx, 8), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r11, %rcx, 8)
	add    $4, %rcx
	dec    %rdx
	jmp    .Lalpha_vec

.Lalpha_vec_done:
	mov    %r15, %rdx
	and    $3, %rdx

.Lalpha_rem:
	test   %rdx, %rdx
	jle    .Lnext_i
	vmulsd %xmm6, (%r11, %rcx, 8), %xmm1
	movsd  %xmm1, (%r11, %rcx, 8)
	add    $1, %rcx
	dec    %rdx
	jmp    .Lalpha_rem

.Lnext_i:
	inc    %r9
	jmp    .Li_loop

.Ldone:
	# Epilogue
	pop    %rax
	pop    %r8
	pop    %r11
	pop    %r10
	pop    %r9
	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	pop    %rbp
	ret
	.size trmm, .-trmm
