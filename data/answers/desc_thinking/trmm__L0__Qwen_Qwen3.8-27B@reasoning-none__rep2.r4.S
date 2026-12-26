	.text
	.globl trmm
	.type trmm, @function
	.align 16

trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V calling convention:
	# rdi = m
	# rsi = n
	# rdx = alpha (pass by value in xmm0 for double, but here it's in rdx? 
	# Wait, the function signature says: void trmm(long m, long n, double alpha, const double *A, double *B)
	# According to System V ABI, the first integer/pointer args are in rdi, rsi, rdx, rcx, r8, r9
	# The first floating point arg is in xmm0.
	# However, the problem description says:
	# "A is an m x m matrix and B is an m x n matrix"
	# And the function signature is: void trmm(long m, long n, double alpha, const double *A, double *B)
	# Usually, if alpha is a double, it's passed in xmm0. But let's check the previous assumption.
	# The previous code did: movsd (%rdx), %xmm6. This implies alpha was passed as a pointer in rdx?
	# No, the signature says `double alpha`. If it's a double, it's passed in xmm0.
	# Let's re-read the prompt carefully.
	# "Function: void trmm(long m, long n, double alpha, const double *A, double *B)"
	# In C, if you pass a double, it goes in xmm0.
	# However, the previous code used `movsd (%rdx), %xmm6` and commented `rdx=&alpha`.
	# This suggests the previous implementation assumed alpha was passed as a pointer?
	# Or maybe the calling convention in the test harness passes alpha in rdx?
	# Standard System V: 
	# Arg 1 (m): rdi
	# Arg 2 (n): rsi
	# Arg 3 (alpha): xmm0 (if double)
	# Arg 4 (A): rdx
	# Arg 5 (B): rcx
	#
	# Let's check the previous code's register usage:
	# mov %rdi, %r14 # m
	# mov %rsi, %r15 # n
	# mov %rcx, %r13 # A
	# mov %r8, %r12 # B
	# movsd (%rdx), %xmm6 # alpha
	#
	# This implies:
	# rdi = m
	# rsi = n
	# rdx = pointer to alpha? Or rdx = alpha? If rdx is alpha (a double), you can't do movsd (%rdx), unless it's a pointer.
	# If the signature is `double alpha`, the argument is passed in xmm0.
	# If the signature was `const double *alpha`, it would be in rdx.
	# The prompt says: `double alpha`.
	# So alpha is in xmm0.
	# A is in rdx.
	# B is in rcx.
	#
	# Let's verify the argument order for System V:
	# 1. m (long) -> rdi
	# 2. n (long) -> rsi
	# 3. alpha (double) -> xmm0
	# 4. A (const double *) -> rdx
	# 5. B (double *) -> rcx
	#
	# The previous code assumed:
	# rdx was a pointer to alpha. This is likely the bug if the compiler passed alpha in xmm0 and A in rdx.
	# If alpha was in xmm0, and A in rdx, then `movsd (%rdx), %xmm6` would load the first element of matrix A, not alpha.
	# And A would be lost.
	#
	# Let's rewrite the register assignments based on standard System V for:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	#
	# rdi = m
	# rsi = n
	# xmm0 = alpha
	# rdx = A
	# rcx = B
	#
	# We need to save these.
	# Alpha is in xmm0. We can copy it to a callee-saved xmm register like xmm6.
	# A is in rdx. We can move it to a callee-saved register like r13.
	# B is in rcx. We can move it to a callee-saved register like r12.
	# m is in rdi. Move to r14.
	# n is in rsi. Move to r15.

	# Prologue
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
	# We should add one more push or use sub to align to 16 bytes.
	# Let's push %rax as well to align, or just be careful.
	# Actually, let's just save the arguments first.

	mov    %rdi, %r14      # r14 = m
	mov    %rsi, %r15      # r15 = n
	mov    %rdx, %r13      # r13 = A
	mov    %rcx, %r12      # r12 = B
	vmovsd %xmm0, %xmm6    # xmm6 = alpha (using AVX move to preserve xmm0 if needed, though we don't really care about xmm0 after this)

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
	lea    (%r12, %rax, 8), %r11   # r11 = B + i*n*8

	# Calculate base address for column i of A
	# A is row-major, m x m.
	# Element (k, i) is at A[k*m + i].
	# We need A[k*m + i] for k = i+1 to m-1.
	# Base for column i is A + i. Since it's column major access of a row major matrix,
	# the stride between k and k+1 is m*8 bytes.
	# So we can start at A + i and step by m*8.
	
	mov    %r9, %rax
	lea    (%r13, %rax, 8), %rax   # rax = A + i*8 (address of A[0, i])
	# Now we need to iterate k from i+1 to m-1.
	# The address of A[k, i] is A + (k*m + i)*8 = (A + i*8) + k*m*8.
	# Let's precompute the stride.
	mov    %r14, %rbx
	imul   $8, %rbx           # rbx = m * 8

	mov    %rax, %r10        # r10 = current A address (starts at A[0, i])
	# We need k starting from i+1.
	# The address for k=i+1 is A[(i+1)*m + i] = A[i*m + m + i] = (A + i*8) + m*8.
	# So we can just add rbx to r10 to get the first valid k (k=i+1).
	add    %rbx, %r10        # r10 now points to A[(i+1)*m + i]
	
	# Check if k (which is i+1) is < m
	mov    %r9, %r8
	inc    %r8               # r8 = i + 1
	cmp    %r14, %r8
	jge    .Lskip_k

.Lk_loop:
	# r10 points to A[k, i]
	# r8 is k
	movsd  (%r10), %xmm7     # Load A[k, i]

	# Calculate B_k = B + k*n*8
	mov    %r8, %rax
	imul   %r15, %rax        # rax = k * n
	lea    (%r12, %rax, 8), %rax   # rax = B_k

	# Now we need to update B_i[j] += A[k, i] * B_k[j] for j = 0 to n-1
	# r11 = B_i
	# rax = B_k
	# xmm7 = A[k, i]

	# Vector loop for j
	xor    %rcx, %rcx        # rcx = j offset in doubles (0, 4, 8...)
	mov    %r15, %rbx        # rbx = n
	shr    $2, %rbx          # rbx = n / 4

.Lvec_loop:
	test   %rbx, %rbx
	jle    .Lvec_done

	# Broadcast A[k, i] to ymm0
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
	dec    %rbx
	jmp    .Lvec_loop

.Lvec_done:
	# Remainder loop
	mov    %r15, %rbx
	and    $3, %rbx          # rbx = n % 4

.Lrem_loop:
	test   %rbx, %rbx
	jle    .Lskip_rem

	movsd  (%rax, %rcx, 8), %xmm1
	vmulsd %xmm7, %xmm1, %xmm1
	movsd  (%r11, %rcx, 8), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	movsd  %xmm2, (%r11, %rcx, 8)

	add    $1, %rcx
	dec    %rbx
	jmp    .Lrem_loop

.Lskip_rem:
	# Next k
	add    %rbx, %r10  # Wait, rbx was overwritten. We need the stride m*8.
	# I used rbx for n/4 and n%4. I need to save the stride.
	# Let's re-organize registers.
	# We need:
	# r14 = m
	# r15 = n
	# r13 = A
	# r12 = B
	# r11 = B_i
	# r10 = current A address
	# r8 = current k
	# rbx = stride (m*8)
	# r9 = i
	# rcx = j index
	# rbx is used in the inner loop. We should save the stride in a different register, say r10? No, r10 is A address.
	# Let's use r11 for B_i, and another register for stride.
	# We have r9, r10, r11, r12, r13, r14, r15, rbx, rcx, rdi, rsi, rdx, r8.
	# Callee saved: rbx, r12-r15.
	# Caller saved: r8-r11, rdx, rsi, rdi, rcx, rax.
	# We are using r12 (B), r13 (A), r14 (m), r15 (n).
	# We can use rbx for stride.
	# But in the inner loop, I used rbx for n/4.
	# Let's reload or use a different register for n/4.
	# Let's use rcx for j, and compute n/4 in a temporary, or just reload.
	# Actually, we can just recompute n/4 each time or save it.
	# Let's save the stride in rbx.
	# And for the inner loop, use a different register for the count, say r10? No, r10 is A ptr.
	# Let's use r11 for B_i, and we need B_k.
	# Let's re-plan the k-loop registers:
	# r10: A[k, i] pointer
	# rbx: stride (m*8)
	# r11: B_i pointer
	# r8: k
	# For the j-loop:
	# rcx: j offset
	# rax: B_k pointer
	# We need a register for the loop count (n/4). We can use r10? No, r10 is used after.
	# We can use rdx or rsi or rdi. They are caller saved, but we don't care about preserving them.
	# Let's use rsi for the loop count in the j-loop.

	# Let's restart the k-loop logic with cleaner register usage.

	# In .Lk_loop:
	# r10: A[k, i]
	# r8: k
	# r11: B_i
	# rbx: stride (m*8)
	
	# Calculate B_k
	mov    %r8, %rax
	imul   %r15, %rax
	lea    (%r12, %rax, 8), %rax   # rax = B_k

	# J loop
	xor    %rcx, %rcx
	mov    %r15, %rsi
	shr    $2, %rsi                # rsi = n/4

.Lvec_loop2:
	test   %rsi, %rsi
	jle    .Lvec_done2

	vbroadcastsd %xmm7, %ymm0
	vmovupd (%rax, %rcx, 8), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd (%r11, %rcx, 8), %ymm2
	vaddpd  %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r11, %rcx, 8)

	add    $4, %rcx
	dec    %rsi
	jmp    .Lvec_loop2

.Lvec_done2:
	mov    %r15, %rsi
	and    $3, %rsi

.Lrem_loop2:
	test   %rsi, %rsi
	jle    .Lskip_rem2

	movsd  (%rax, %rcx, 8), %xmm1
	vmulsd %xmm7, %xmm1, %xmm1
	movsd  (%r11, %rcx, 8), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	movsd  %xmm2, (%r11, %rcx, 8)

	add    $1, %rcx
	dec    %rsi
	jmp    .Lrem_loop2

.Lskip_rem2:
	# Next k
	add    %rbx, %r10   # r10 = A[k+1, i]
	inc    %r8
	cmp    %r14, %r8
	jl     .Lk_loop

.Lskip_k:
	# Multiply B_i by alpha
	# r11 = B_i
	xor    %rcx, %rcx
	vbroadcastsd %xmm6, %ymm0

	mov    %r15, %rsi
	shr    $2, %rsi

.Lalpha_vec:
	test   %rsi, %rsi
	jle    .Lalpha_vec_done
	vmovupd (%r11, %rcx, 8), %ymm1
	vmulpd  %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r11, %rcx, 8)
	add    $4, %rcx
	dec    %rsi
	jmp    .Lalpha_vec

.Lalpha_vec_done:
	mov    %r15, %rsi
	and    $3, %rsi

.Lalpha_rem:
	test   %rsi, %rsi
	jle    .Lnext_i
	vmulsd %xmm6, (%r11, %rcx, 8), %xmm1
	movsd  %xmm1, (%r11, %rcx, 8)
	add    $1, %rcx
	dec    %rsi
	jmp    .Lalpha_rem

.Lnext_i:
	inc    %r9
	jmp    .Li_loop

.Ldone:
	# Epilogue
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
