	.text
	.globl lu
	.type lu, @function

# Function: long lu(long n, double *A, long *ipiv)
# System V x86-64:
#   %rdi = n
#   %rsi = A
#   %rdx = ipiv
# Returns in %rax

	.section .rodata
.Lmask_abs:
	.long 0x7FFFFFFF
	.long 0x7FFFFFFF
	.size .Lmask_abs, 8
.Lzero:
	.long 0x0
	.long 0x0
	.size .Lzero, 8
	.text

lu:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbx

	movq %rdi, %r15        # r15 = n
	movq %rsi, %r12        # r12 = A
	movq %rdx, %r13        # r13 = ipiv
	movq $0, %rax          # default return value 0

	cmpq $0, %r15
	jle .Ldone

	movq $0, %r14          # r14 = k = 0

.Lk_loop:
	# k = r14
	cmpq %r15, %r14
	jge .Ldone_k

	# Find pivot in column k, rows k..n-1
	movq %r14, %r10        # r10 = p = k

	# Compute offset of A[k][k] = k*n + k
	movq %r14, %r8
	imulq %r15, %r8
	addq %r14, %r8
	movsd (%r12, %r8), %xmm4   # xmm4 = A[k][k], current best value

	# Search from row k+1 to n-1
	movq %r14, %r11        # r11 = i = k+1
	addq $1, %r11
	cmpq %r15, %r11
	jge .Lafter_search

.Lsearch_loop:
	# i = r11
	# Compute offset A[i][k] = i*n + k
	movq %r11, %r8
	imulq %r15, %r8
	addq %r14, %r8
	movsd (%r12, %r8), %xmm5   # xmm5 = A[i][k]

	# Compare |A[i][k]| > |A[p][k]|
	movdqa %xmm5, %xmm6
	andpd .Lmask_abs(%rip), %xmm6    # xmm6 = |A[i][k]|

	movdqa %xmm4, %xmm7
	andpd .Lmask_abs(%rip), %xmm7    # xmm7 = |A[p][k]|

	ucomisd %xmm7, %xmm6
	jbe .Lskip_swap_pivot

	movq %r11, %r10        # p = i
	movsd %xmm5, %xmm4     # best = A[i][k]

.Lskip_swap_pivot:
	addq $1, %r11
	cmpq %r15, %r11
	jl .Lsearch_loop

.Lafter_search:
	# r10 = p, xmm4 = A[p][k]

	# Store ipiv[k] = p
	movq %r10, (%r13, %r14, 8)

	# Check if pivot is zero: |A[p][k]| == 0
	movdqa %xmm4, %xmm6
	andpd .Lmask_abs(%rip), %xmm6
	ucomisd .Lzero(%rip), %xmm6
	je .Lpivot_zero

	# Swap rows k and p if p != k
	cmpq %r14, %r10
	je .Lno_swap

.Lswap_rows:
	movq $0, %r11          # j = 0
.Lswap_inner:
	# A[k][j] offset = k*n + j
	movq %r14, %r8
	imulq %r15, %r8
	addq %r11, %r8
	movsd (%r12, %r8), %xmm5

	# A[p][j] offset = p*n + j
	movq %r10, %r9
	imulq %r15, %r9
	addq %r11, %r9
	movsd (%r12, %r9), %xmm6

	# Swap
	movsd %xmm6, (%r12, %r8)
	movsd %xmm5, (%r12, %r9)

	addq $1, %r11
	cmpq %r15, %r11
	jl .Lswap_inner

.Lno_swap:
	# After swap, A[k][k] is the pivot. Reload it.
	movq %r14, %r8
	imulq %r15, %r8
	addq %r14, %r8
	movsd (%r12, %r8), %xmm4   # xmm4 = A[k][k]

	# Eliminate below diagonal
	movq %r14, %r11        # i starts at k+1
	addq $1, %r11
	cmpq %r15, %r11
	jge .Lend_k_loop

.Leliminate_rows:
	# i = r11
	movq %r11, %r8
	imulq %r15, %r8
	addq %r14, %r8
	movsd (%r12, %r8), %xmm5   # xmm5 = A[i][k]

	divsd %xmm4, %xmm5         # factor = A[i][k] / A[k][k]
	movsd %xmm5, (%r12, %r8)   # A[i][k] = factor

	movq %r14, %r9
	addq $1, %r9
	cmpq %r15, %r9
	jge .Lnext_i

.Leliminate_cols:
	movq %r11, %r8
	imulq %r15, %r8
	addq %r9, %r8
	movsd (%r12, %r8), %xmm6   # A[i][j]

	movq %r14, %r10
	imulq %r15, %r10
	addq %r9, %r10
	movsd (%r12, %r10), %xmm7   # A[k][j]

	mulsd %xmm7, %xmm5
	subsd %xmm5, %xmm6
	movsd %xmm6, (%r12, %r8)

	addq $1, %r9
	cmpq %r15, %r9
	jl .Leliminate_cols

.Lnext_i:
	addq $1, %r11
	cmpq %r15, %r11
	jl .Leliminate_rows

.Lend_k_loop:
	addq $1, %r14
	jmp .Lk_loop

.Lpivot_zero:
	movq %r14, %rax
	addq $1, %rax
	jmp .Ldone

.Ldone_k:
.Ldone:
	popl %rbx
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	leave
	ret

	.size lu, .-lu
