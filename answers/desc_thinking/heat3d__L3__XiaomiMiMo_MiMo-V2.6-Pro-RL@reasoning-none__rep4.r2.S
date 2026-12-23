	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi=tsteps  rsi=n  rdx=A  rcx=B
#
# Element (i,j,k) is at byte-offset ((i*n+j)*n+k)*8.
# Interior points: 1 <= i,j,k <= n-2.
#
# One step: B[i,j,k] = A[i,j,k] + 0.125*(
#            A[i-1,j,k]+A[i+1,j,k]+A[i,j-1,k]+A[i,j+1,k]+A[i,j,k-1]+A[i,j,k+1]
#            - 6*A[i,j,k] )   for all interior (i,j,k)
# then same from B back to A.

heat3d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.L_exit

	movq	%rdi, %r15        # r15 = tsteps counter
	movq	%rsi, %rbx        # rbx = n
	movq	%rdx, %r12        # r12 = cur
	movq	%rcx, %r13        # r13 = nxt

	movq	%rbx, %rax
	imulq	%rbx, %rax       # rax = n*n
	shlq	$3, %rax           # rax = n*n*8  = i-stride bytes
	movq	%rax, %r9

	movq	%rbx, %rax
	shlq	$3, %rax           # rax = n*8    = j-stride bytes
	movq	%rax, %r10

	movq	$8, %r11           # k-stride bytes = 8

	movabs  $0x3FC0000000000000, %rax
	movq	%rax, %xmm7       # xmm7 = 0.125

.L_ts_loop:
	# ---- pass 1: cur -> nxt ----
	call	.L_do_pass
	xchg	%r12, %r13

	# ---- pass 2: cur -> nxt ----
	call	.L_do_pass
	xchg	%r12, %r13

	decq	%r15
	jg	.L_ts_loop

.L_exit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# ----------------------------------------------------------------------
# .L_do_pass:  Process all interior points (i,j,k), 1<=i,j,k<=n-2.
#   r12 = cur base ptr, r13 = nxt base ptr, rbx = n
#   r9 = i-byte-stride, r10 = j-byte-stride, r11 = k-byte-stride (=8)
#   xmm7 = 0.125
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, xmm0..xmm6
# Preserves: rbx, r9-r17, r12, r13, r15, xmm7

.L_do_pass:
	# i loop: i = 1 .. n-2
	movq	$1, %rax
.L_i_loop:
	movq	%rbx, %rcx
	subq	$2, %rcx
	cmpq	%rcx, %rax
	jg	.L_pass_done

	# j loop
	movq	$1, %rdx
.L_j_loop:
	cmpq	%rcx, %rdx
	jg	.L_j_done

	# k loop
	movq	$1, %rdi
.L_k_loop:
	cmpq	%rcx, %rdi
	jg	.L_k_done

	# --- Compute byte offset e = ((i*n+j)*n+k)*8 ---
	movq	%rax, %rsi        # save i
	movq	%rax, %r8
	imulq	%rbx, %r8        # r8 = i*n
	addq	%rdx, %r8         # r8 = i*n + j
	imulq	%rbx, %r8        # r8 = (i*n+j)*n
	addq	%rdi, %r8         # r8 = (i*n+j)*n + k
	shlq	$3, %r8           # r8 = byte offset of element (i,j,k)
	movq	%rsi, %rax        # restore i

	# Load cur[e]
	movsd	(%r12,%r8), %xmm0

	# Load cur[e - i-stride]  (i-1, j, k)
	movq	%r8, %rsi
	subq	%r9, %rsi
	movsd	(%r12,%rsi), %xmm1

	# Load cur[e + i-stride]  (i+1, j, k)
	addq	%r9, %rsi
	addq	%r9, %rsi          # rsi = e + i-stride
	movsd	(%r12,%rsi), %xmm2

	# Load cur[e - j-stride]  (i, j-1, k)
	movq	%r8, %rsi
	subq	%r10, %rsi
	movsd	(%r12,%rsi), %xmm3

	# Load cur[e + j-stride]  (i, j+1, k)
	addq	%r10, %rsi
	addq	%r10, %rsi
	movsd	(%r12,%rsi), %xmm4

	# Load cur[e - k-stride]  (i, j, k-1)
	movsd	-8(%r12,%r8), %xmm5

	# Load cur[e + k-stride]  (i, j, k+1)
	movsd	8(%r12,%r8), %xmm6

	# Compute sum of neighbors - 6*center
	addsd	%xmm1, %xmm2
	addsd	%xmm3, %xmm4
	addsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm6      # xmm6 = sum of 6 neighbors

	movsd	%xmm0, %xmm1      # xmm1 = center
	addsd	%xmm0, %xmm0      # xmm0 = 2*center
	addsd	%xmm0, %xmm1      # xmm1 = 3*center ... not good

	# Redo: need sum_neighbors - 6*center
	# Let's just load center again
	movsd	(%r12,%r8), %xmm0
	movsd	%xmm0, %xmm1
	addsd	%xmm0, %xmm0      # 2*center
	addsd	%xmm1, %xmm0      # 3*center

	# xmm6 has sum_neighbors, xmm0 has 3*center
	# sum_neighbors - 6*center = sum_neighbors - 2*3*center
	addsd	%xmm0, %xmm0      # 6*center
	subsd	%xmm0, %xmm6      # sum_neighbors - 6*center (stored in xmm6)

	# Multiply by 0.125
	mulsd	%xmm7, %xmm6

	# Add center
	movsd	(%r12,%r8), %xmm0
	addsd	%xmm6, %xmm0

	# Store to nxt[e]
	movsd	%xmm0, (%r13,%r8)

	incq	%rdi
	jmp	.L_k_loop

.L_k_done:
	incq	%rdx
	jmp	.L_j_loop

.L_j_done:
	incq	%rax
	jmp	.L_i_loop

.L_pass_done:
	ret

	.size	heat3d, .-heat3d
