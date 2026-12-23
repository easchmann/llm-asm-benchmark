	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64:
#   %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl
#   %xmm0=alpha, %xmm1=beta
#   %r8=tmp, %r9=A
#   B=[orig_rsp+0], C=[orig_rsp+8], D=[orig_rsp+16]

mm2:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	movq %rsp, %rbp

	# orig_rsp = rbp + 64 (8 pushes × 8 bytes)
	movq 64(%rbp), %r10       # r10 = B
	movq 72(%rbp), %r11       # r11 = C
	movq 80(%rbp), %r12       # r12 = D

	# === Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] ===
	movl $0, %r13d            # i
.Lp1_i:
	cmpq %rdi, %r13
	jge .Lp1_done

	# rbx = A + i*nk
	movq %r13, %rbx
	imulq %rdx, %rbx
	addq %r9, %rbx            # rbx = A + i*nk

	movl $0, %r14d            # j
.Lp1_j:
	cmpq %rsi, %r14
	jge .Lp1_ni

	xorpd %xmm2, %xmm2        # sum = 0
	movl $0, %eax             # k
.Lp1_k:
	cmpq %rdx, %rax
	jge .Lp1_kd

	movsd 8(%rbx,%rax), %xmm3       # A[i][k]
	movq %rax, %r15
	imulq %rsi, %r15                # k*nj
	addq %r14, %r15                 # k*nj+j
	movsd 8(%r10,%r15), %xmm4       # B[k][j]

	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2

	incl %eax
	jmp .Lp1_k

.Lp1_kd:
	mulsd %xmm0, %xmm2        # alpha * sum
	movq %r13, %r15
	imulq %rsi, %r15          # i*nj
	addq %r14, %r15           # i*nj+j
	movsd %xmm2, 8(%r8,%r15)

	incl %r14
	jmp .Lp1_j

.Lp1_ni:
	incl %r13
	jmp .Lp1_i

.Lp1_done:
	# === Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ===
	movl $0, %r13d            # i
.Lp2_i:
	cmpq %rdi, %r13
	jge .Lp2_done

	# rbx = tmp + i*nj
	movq %r13, %rbx
	imulq %rsi, %rbx
	addq %r8, %rbx            # rbx = tmp_row

	# r15 = D + i*nl
	movq %r13, %r15
	imulq %rcx, %r15
	addq %r12, %r15           # r15 = D_row

	movl $0, %r14d            # j (over nl)
.Lp2_j:
	cmpq %rcx, %r14
	jge .Lp2_ni

	xorpd %xmm2, %xmm2        # sum = 0
	movsd 8(%r15,%r14), %xmm3  # xmm3 = D[i][j]
	movl $0, %eax             # k (over nj)
.Lp2_k:
	cmpq %rsi, %rax
	jge .Lp2_kd

	movsd 8(%rbx,%rax), %xmm4    # tmp[i][k]
	movq %rax, %r10
	imulq %rcx, %r10              # k*nl
	addq %r14, %r10               # k*nl+j
	movsd 8(%r11,%r10), %xmm5     # C[k][j]

	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm2

	incl %eax
	jmp .Lp2_k

.Lp2_kd:
	mulsd %xmm1, %xmm3        # beta * D[i][j]
	addsd %xmm2, %xmm3        # + sum
	movsd %xmm3, 8(%r15,%r14)  # store D[i][j]

	incl %r14
	jmp .Lp2_j

.Lp2_ni:
	incl %r13
	jmp .Lp2_i

.Lp2_done:
	leave
	ret

	.size mm2, .-mm2
