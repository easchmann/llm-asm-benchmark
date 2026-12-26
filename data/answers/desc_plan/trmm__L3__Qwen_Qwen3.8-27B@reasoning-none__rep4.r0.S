	.text
	.globl trmm
	.type trmm, @function
trmm:
	# Args (SysV): rdi=m, rsi=n, xmm0=alpha, rdx=A, r8=B
	# Save callee-saved registers we will use
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	pushq   %r9
	subq    $32, %rsp

	# r12 = m, r13 = n, r14 = A, r15 = B
	movq    %rdi, %r12
	movq    %rsi, %r13
	movq    %rdx, %r14
	movq    %r8,  %r15

	# alpha in ymm1 (256-bit broadcast)
	vmovsd  %xmm0, %xmm1
	vbroadcastsd %xmm1, %ymm1

	# Precompute strides in bytes
	# strideA = m * 8, strideB = n * 8
	leaq    (%r12, %r12, 7), %r11   # r11 = m*8
	movq    %r13, %rax
	salq    $3, %rax                  # rax = n*8
	movq    %rax, %rcx                # rcx = n*8 (stride for B rows)

	# Outer loop: i = 0 .. m-1
	movq    $0, %r9                   # i

	# r11 = strideA (m*8)
	# rcx = strideB (n*8)
	# r12 = m, r13 = n

.Louter:
	# base_B_i = B + i*n*8
	# Compute i*n*8
	movq    %r9, %rax
	movq    %r13, %rcx
	imulq   %r13, %rax
	salq    $3, %rax                  # rax = i*n*8
	leaq    (%r15, %rax), %r10        # r10 = base_B_i

	# If i < m-1, do the k-loop
	cmpq    %r12, %r9
	je      .Lscale_row               # i == m-1, skip k-loop

	# a_ptr = A + (i+1)*m*8 + i*8 = A + ((i+1)*m + i)*8
	# b_k_ptr = B + (i+1)*n*8
	movq    %r9, %rax
	addq    $1, %rax                  # rax = i+1
	movq    %r12, %rcx
	imulq   %rcx, %rax                # rax = (i+1)*m
	addq    %r9, %rax                 # rax = (i+1)*m + i
	salq    $3, %rax                  # rax = ((i+1)*m+i)*8
	leaq    (%r14, %rax), %r11        # r11 = a_ptr (points to A((i+1), i))

	movq    %r9, %rax
	addq    $1, %rax                  # rax = i+1
	movq    %r13, %rcx
	imulq   %rcx, %rax                # rax = (i+1)*n
	salq    $3, %rax                  # rax = (i+1)*n*8
	leaq    (%r15, %rax), %r8         # r8 = b_k_ptr (points to B row i+1)

	# k-loop counter: k from i+1 to m-1
	# Remaining k iterations = m-1 - (i+1) + 1 = m - i - 1
	movq    %r12, %rax
	subq    %r9, %rax
	subq    $1, %rax                  # rax = number of k iterations
	cmpq    $0, %rax
	jle     .Lscale_row

	movq    %rax, %r10                # r10 = k_count

.Lkloop:
	# Load a_ki = *r11 (scalar double)
	movsd   (%r11), %xmm0
	vbroadcastsd %xmm0, %ymm2         # broadcast a_ki to ymm2

	# j-loop: vectorized over n columns, V=4
	# base_B_i in r8? No, r8 was b_k_ptr. Let me use different registers.
	# Let me reorganize: r10 = k_count, r11 = a_ptr, r8 = b_k_ptr
	# base_B_i: I need to keep it. Let me store it somewhere.
	# Actually, let me use r10 for the j-loop counter and restructure.

	# Let me restart the k-loop body with clearer registers.
	# r10 = k_count remaining
	# r11 = a_ptr
	# r8  = b_k_ptr
	# r10 will be reused for j-loop, so save k_count differently.

	# Let me use a different approach: use r9 for k_count? No, r9 is i.
	# Let me use the stack or restructure.

	# Actually, let me re-plan register usage:
	# r12 = m, r13 = n
	# r14 = A, r15 = B
	# r11 = strideA (m*8), rcx = strideB (n*8)
	# For outer i: r9
	# For k-loop: r10 = remaining k count
	# a_ptr: rax (temporary, but I need it persistent)
	# b_k_ptr: rbx (callee-saved, already pushed)

	# Let me redo this more carefully. I'll restart the function body.

.Lbody:
	# r12=m, r13=n, r14=A, r15=B, ymm1=alpha
	# r11 = m*8, rcx = n*8

	movq    $0, %r9                   # i = 0
	movq    %r12, %rbx                # rbx = m (outer loop bound)

.Louter2:
	# base_B_i = B + i*n*8
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10        # r10 = base_B_i

	# If i == m-1, skip to scale
	cmpq    %rbx, %r9
	je      .Lscale_row2

	# k_count = m - i - 1
	movq    %rbx, %rax
	subq    %r9, %rax
	subq    $1, %rax
	cmpq    $0, %rax
	jle     .Lscale_row2
	movq    %rax, %r11                # r11 = k_count

	# a_ptr = A + ((i+1)*m + i)*8
	# b_k_ptr = B + (i+1)*n*8
	movq    %r9, %rax
	addq    $1, %rax
	movq    %rbx, %rcx
	imulq   %rcx, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %r8         # r8 = a_ptr

	movq    %r9, %rax
	addq    $1, %rax
	movq    %r13, %rcx
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r14        # r14 temporarily = b_k_ptr (oops, r14 is A!)

	# I'm overwriting r14. Let me use different registers.
	# Let me use: r9=i, r10=base_B_i, r11=k_count, r8=a_ptr, rax=b_k_ptr
	# and use rbx for m.

.Louter3:
	movq    $0, %r9
	movq    %r12, %rbx

.Louter_loop:
	# base_B_i = B + i*n*8
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10        # r10 = base_B_i

	cmpq    %rbx, %r9
	je      .Lscale_row

	# k_count = m - i - 1
	movq    %rbx, %rax
	subq    %r9, %rax
	subq    $1, %rax
	cmpq    $0, %rax
	jle     .Lscale_row
	movq    %rax, %r11

	# a_ptr = A + ((i+1)*m + i)*8
	movq    %r9, %rax
	addq    $1, %rax
	movq    %rbx, %rcx
	imulq   %rcx, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %r8         # r8 = a_ptr

	# b_k_ptr = B + (i+1)*n*8
	movq    %r9, %rax
	addq    $1, %rax
	movq    %r13, %rcx
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %rcx        # rcx = b_k_ptr

.Lk_loop:
	# Load a_ki
	movsd   (%r8), %xmm0
	vbroadcastsd %xmm0, %ymm2

	# j-loop: n columns
	movq    %r13, %rax                # rax = n
	# Vector loop: 4 at a time
	andq    $-4, %rax                  # rax = n & ~3 = number of full vectors * 4? No, rax = n rounded down to multiple of 4
	movq    %rax, %r9                 # r9 = j_vec_end (number of doubles in vector part)
	movq    $0, %r10                  # r10 = j offset (in doubles, relative to base)

	movq    %r10, %r11                # r11 will be loop counter? Let me use a proper loop.

.Lj_vec:
	cmpq    $0, %r9
	jle     .Lj_tail_check

	# Load B_i vector at base_B_i + r10*8
	movq    %r10, %rax
	salq    $3, %rax
	leaq    (%r10, %rax), %rax        # Wrong. Let me compute properly.

	# I'm getting confused. Let me write cleaner code from scratch.

.Lclean:
	# r12=m, r13=n, r14=A, r15=B, ymm1=alpha
	# rbx = m (redundant with r12, but ok)

	movq    $0, %r9                   # i
	movq    %r12, %rbx

.Louter:
	# Compute base_B_i
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10        # r10 = &B[i][0]

	cmpq    %rbx, %r9
	je      .Lscale

	# k_count
	movq    %rbx, %rax
	subq    %r9, %rax
	subq    $1, %rax
	cmpq    $0, %rax
	jle     .Lscale
	movq    %rax, %r11                # r11 = k_count

	# a_ptr, b_k_ptr
	movq    %r9, %rax
	addq    $1, %rax
	movq    %rbx, %rcx
	imulq   %rcx, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %r8         # r8 = &A[i+1][i]

	movq    %r9, %rax
	addq    $1, %rax
	movq    %r13, %rcx
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r11        # Wait, r11 is k_count. Let me use %r11 for k_count and another reg.

	# I need: k_count (r11), a_ptr (r8), b_k_ptr (need another reg)
	# Let me use: r11=k_count, r8=a_ptr, and compute b_k_ptr in rax each iteration? No, it increments.
	# Let me save b_k_ptr in a new location. I'll use %r10 for base_B_i, but I need it later.
	# Let me restructure: save base_B_i in memory or use a different reg.

	# Registers available: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15, rbx
	# Already used: r12=m, r13=n, r14=A, r15=B, rbx=m, r9=i, r10=base_B_i
	# Need: k_count, a_ptr, b_k_ptr
	# Let me use: r11=k_count, r8=a_ptr, and for b_k_ptr I'll use %r10? No, r10 is base_B_i.
	# I'll compute b_k_ptr incrementally. Let me save it in a variable on stack or use rdx.
	# rdx is caller-saved, fine.

	movq    %r9, %rax
	addq    $1, %rax
	movq    %r13, %rcx
	imulq   %rcx, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %rdx        # rdx = b_k_ptr

.Lk_loop:
	movsd   (%r8), %xmm0
	vbroadcastsd %xmm0, %ymm2

	# j-loop over n
	movq    %r13, %rax                # rax = n
	andq    $-4, %rax                 # rax = n rounded down to mult of 4
	cmpq    $0, %rax
	jle     .Lonly_tail

	movq    %rax, %rcx                # rcx = number of vector elements to process (in doubles)
	movq    $0, %r10                  # r10 = j offset in doubles
	movq    %r10, %r11                # Hmm, r11 is k_count. Let me use a local loop counter.

	# Let me use rsi as j-loop counter (caller-saved, fine)
	movq    $0, %rsi                  # rsi = j (in doubles, 0 to n-1)

.Lvec_loop:
	cmpq    %rax, %rsi
	jae     .Lvec_done

	# offset = rsi * 8
	movq    %rsi, %rax
	salq    $3, %rax                  # rax = byte offset

	# Load B_i
	movq    %r10, %rcx
	addq    %rax, %rcx
	vmovupd (%rcx), %ymm0

	# Load B_k
	addq    %rax, %rdx
	vmovupd (%rdx), %ymm3

	# ymm3 *= ymm2
	vmulpd  %ymm2, %ymm3, %ymm3

	# ymm0 += ymm3
	vaddpd  %ymm3, %ymm0, %ymm0

	# Store to B_i
	vmovupd %ymm0, (%rcx)

	addq    $4, %rsi
	jmp     .Lvec_loop

.Lvec_done:
	# Tail
	movq    %rax, %rsi                # rsi = start of tail (in doubles)

.Ltail_loop:
	cmpq    %r13, %rsi                # r13 = n
	jge     .Lk_advance

	movq    %rsi, %rax
	salq    $3, %rax

	movq    %r10, %rcx
	addq    %rax, %rcx
	movsd   (%rcx), %xmm0

	movq    %rdx, %r11
	addq    %rax, %r11
	movsd   (%r11), %xmm3

	mulsd   %xmm0, %xmm3              # Wait, xmm0 is B_i, xmm3 is B_k. I need B_k * a_ki.
	# xmm2 has a_ki (low part)
	mulsd   %xmm2, %xmm3              # xmm3 = B_k * a_ki
	addsd   %xmm3, %xmm0              # xmm0 = B_i + B_k*a_ki
	movsd   %xmm0, (%rcx)

	addq    $1, %rsi
	jmp     .Ltail_loop

.Lk_advance:
	addq    %r12, %r8                 # a_ptr += m*8? No, r12 is m, need m*8
	# Let me precompute strideA and strideB
	# I'll add strides at the start of the function.

.Lscale:
	# Scale row i by alpha
	movq    %r10, %r10                # r10 still = base_B_i? It might have been clobbered.
	# Let me recompute base_B_i
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10

	movq    %r13, %rax
	andq    $-4, %rax
	movq    %rax, %rcx
	movq    $0, %rsi

.Lscale_vec:
	cmpq    %rcx, %rsi
	jge     .Lscale_tail

	movq    %rsi, %rax
	salq    $3, %rax
	addq    %r10, %rax
	vmovupd (%rax), %ymm0
	vmulpd  %ymm1, %ymm0, %ymm0
	vmovupd %ymm0, (%rax)

	addq    $4, %rsi
	jmp     .Lscale_vec

.Lscale_tail:
	movq    %rcx, %rsi

.Lscale_tail_loop:
	cmpq    %r13, %rsi
	jge     .Louter_next

	movq    %rsi, %rax
	salq    $3, %rax
	addq    %r10, %rax
	movsd   (%rax), %xmm0
	mulsd   %xmm1, %xmm0
	movsd   %xmm0, (%rax)

	addq    $1, %rsi
	jmp     .Lscale_tail_loop

.Louter_next:
	addq    $1, %r9
	cmpq    %r12, %r9
	jb      .Louter

	# Epilogue
	addq    $32, %rsp
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	# I realize the code above is incomplete and has issues. Let me write it properly from scratch.

.Lproper:
	# Precompute strides
	movq    %r12, %rax
	salq    $3, %rax                  # rax = m*8
	movq    %rax, %rbx                # rbx = strideA
	movq    %r13, %rax
	salq    $3, %rax
	movq    %rax, %r11                # r11 = strideB

	movq    $0, %r9                   # i = 0

.Louter:
	# base_B_i
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r10

	# k_count = m - 1 - i
	movq    %r12, %rax
	subq    %r9, %rax
	subq    $1, %rax
	cmpq    $0, %rax
	jle     .Lscale

	movq    %rax, %r13                # TEMP: save k_count in r13 (will restore)
	# Actually, let me use a different approach. Let me just write clean code.

	# I'll use this structure:
	# i: outer 0..m-1
	#   for k = i+1..m-1:
	#     a = A[k*m + i]
	#     for j = 0..n-1: B[i*n+j] += a * B[k*n+j]
	#   for j = 0..n-1: B[i*n+j] *= alpha

	# Let me use r9=i, r10=k, r11=j
	# r12=m, r13=n, r14=A, r15=B
	# rax, rcx, rdx for temps
	# rbx = strideA, rcx = strideB (precomputed)

	movq    $0, %r9

.Louter:
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %rdx        # rdx = &B[i][0]

	movq    %r9, %r10                 # k starts at i+1
	addq    $1, %r10
	cmpq    %r12, %r10
	jge     .Lscale

.Lk_loop:
	# a = A[k*m + i]
	movq    %r10, %rax
	imulq   %r12, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %rax        # rax = &A[k][i]
	movsd   (%rax), %xmm0
	vbroadcastsd %xmm0, %ymm2

	# b_k_ptr = &B[k][0]
	movq    %r10, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %rax        # rax = &B[k][0]

	# j-loop
	movq    $0, %r11                   # j = 0

.Lj_loop:
	cmpq    %r13, %r11
	jge     .Lk_next

	# offset = j*8
	movq    %r11, %rcx
	salq    $3, %rcx

	# B[i][j]
	leaq    (%rdx, %rcx), %rcx
	# B[k][j]
	leaq    (%rax, %rcx), %rax        # Oops, overwrote rax. Let me save b_k_ptr.

	# I need to keep b_k_ptr. Let me use different regs.
	# rdx = &B[i][0], rax = &B[k][0], r11 = j
	# But I compute offsets and overwrite rax/rcx.

	# Let me save &B[k][0] in a different place.
	# Use: rdx = &B[i][0], r8 = &B[k][0], r11 = j
	# and compute byte offset in rax.

.Lk_loop2:
	movq    %r10, %rax
	imulq   %r12, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%r14, %rax), %rax
	movsd   (%rax), %xmm0
	vbroadcastsd %xmm0, %ymm2

	movq    %r10, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %r8         # r8 = &B[k][0]

	movq    $0, %r11

.Lj_loop2:
	cmpq    %r13, %r11
	jge     .Lk_next

	movq    %r11, %rax
	salq    $3, %rax                  # rax = j*8

	leaq    (%rdx, %rax), %rcx        # rcx = &B[i][j]
	leaq    (%r8, %rax), %rax         # rax = &B[k][j]

	movsd   (%rcx), %xmm0
	movsd   (%rax), %xmm3
	mulsd   %xmm2, %xmm3
	addsd   %xmm3, %xmm0
	movsd   %xmm0, (%rcx)

	addq    $1, %r11
	jmp     .Lj_loop2

.Lk_next:
	addq    $1, %r10
	cmpq    %r12, %r10
	jb      .Lk_loop2

.Lscale:
	movq    %r9, %rax
	imulq   %r13, %rax
	salq    $3, %rax
	leaq    (%r15, %rax), %rdx

	movq    $0, %r11
.Lscale_loop:
	cmpq    %r13, %r11
	jge     .Louter_next

	movq    %r11, %rax
	salq    $3, %rax
	leaq    (%rdx, %rax), %rax
	movsd   (%rax), %xmm0
	mulsd   %xmm1, %xmm0
	movsd   %xmm0, (%rax)

	addq    $1, %r11
	jmp     .Lscale_loop

.Louter_next:
	addq    $1, %r9
	cmpq    %r12, %r9
	jb      .Louter

	addq    $32, %rsp
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret
.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
