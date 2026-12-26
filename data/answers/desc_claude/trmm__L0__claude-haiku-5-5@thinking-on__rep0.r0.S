	.text
	.globl trmm
	.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Row i of B is accumulated in registers, one block of 4 columns at a time
# (scalar for the tail). Rows k > i of B are never written while row i is
# being computed, so the in-place update matches the reference order.
# Mul then add (no FMA) keeps results bit-identical to the reference loop.
#
# Register use:
#   r8  = i            r9  = j            r10 = k
#   r11 = &B[i,0]      r12 = m*8          r13 = n*8
#   r14 = walk over A[k,i]               r15 = &A[i+1,i]
#   rbx = &B[i,j]      rbp = walk over B[k,j]
#   ymm14 = broadcast alpha              xmm15 = alpha (scalar)

trmm:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	vmovapd %xmm0, %xmm15           # scalar alpha
	vbroadcastsd %xmm15, %ymm14     # vector alpha
	mov %rdi, %r12
	shl $3, %r12                    # r12 = m*8
	mov %rsi, %r13
	shl $3, %r13                    # r13 = n*8

	xor %r8, %r8                    # i = 0
.Li:
	cmp %rdi, %r8
	jge .Ldone

	mov %r8, %rax
	imul %rsi, %rax                 # i*n
	lea (%rcx,%rax,8), %r11         # r11 = &B[i,0]

	mov %r8, %rax
	imul %rdi, %rax                 # i*m
	add %rdi, %rax                  # (i+1)*m
	add %r8, %rax                   # (i+1)*m + i
	lea (%rdx,%rax,8), %r15         # r15 = &A[i+1,i]

	xor %r9, %r9                    # j = 0

# ---- vector loop: 4 columns of row i at a time ----
.Lj4:
	lea 4(%r9), %rax
	cmp %rsi, %rax
	jg .Ljtail                      # if j+4 > n, go to scalar tail

	lea (%r11,%r9,8), %rbx          # rbx = &B[i,j]
	vmovupd (%rbx), %ymm1           # acc = B[i,j..j+3]
	mov %r15, %r14                  # r14 = &A[k,i], k = i+1
	lea (%rbx,%r13), %rbp           # rbp = &B[i+1,j]
	lea 1(%r8), %r10                # k = i+1
.Lk4:
	cmp %rdi, %r10
	jge .Lk4done
	vbroadcastsd (%r14), %ymm2      # a = A[k,i]
	vmulpd (%rbp), %ymm2, %ymm2     # a * B[k,j..j+3]
	vaddpd %ymm2, %ymm1, %ymm1      # acc += product
	add %r12, %r14                  # next row of A (column i)
	add %r13, %rbp                  # next row of B
	inc %r10
	jmp .Lk4
.Lk4done:
	vmulpd %ymm14, %ymm1, %ymm1     # acc *= alpha
	vmovupd %ymm1, (%rbx)           # store B[i,j..j+3]
	add $4, %r9
	jmp .Lj4

# ---- scalar tail: remaining 0..3 columns ----
.Ljtail:
	cmp %rsi, %r9
	jge .Lnexti

	lea (%r11,%r9,8), %rbx          # rbx = &B[i,j]
	vmovsd (%rbx), %xmm1            # acc = B[i,j]
	mov %r15, %r14
	lea (%rbx,%r13), %rbp           # rbp = &B[i+1,j]
	lea 1(%r8), %r10                # k = i+1
.Lk1:
	cmp %rdi, %r10
	jge .Lk1done
	vmovsd (%r14), %xmm2            # a = A[k,i]
	vmulsd (%rbp), %xmm2, %xmm2     # a * B[k,j]
	vaddsd %xmm2, %xmm1, %xmm1      # acc += product
	add %r12, %r14
	add %r13, %rbp
	inc %r10
	jmp .Lk1
.Lk1done:
	vmulsd %xmm15, %xmm1, %xmm1     # acc *= alpha
	vmovsd %xmm1, (%rbx)
	inc %r9
	jmp .Ljtail

.Lnexti:
	inc %r8
	jmp .Li

.Ldone:
	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
