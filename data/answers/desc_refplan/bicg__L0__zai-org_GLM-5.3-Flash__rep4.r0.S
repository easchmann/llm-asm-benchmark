# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=stack (7th arg)
#
# s[j] += r[i] * A[i*m+j]    (s has m elements, zeroed first)
# q[i]  = sum_j A[i*m+j]*p[j] (q has n elements, one per row)

	.text
	.globl bicg
	.type  bicg, @function
bicg:
	# fetch 7th argument (r) from stack; 0(%rsp) is return address
	movq 8(%rsp), %r10

	# r11 = m & -4 : end index for the vector part of the column loops
	movq %rdi, %r11
	andq $-4, %r11

	# ---- clear s[0..m-1] (contents undefined on entry) ----
	vxorpd %ymm0, %ymm0, %ymm0
	xorl %eax, %eax
.Lclear_vec:
	cmpq %r11, %rax
	jae .Lclear_tail
	vmovups %ymm0, (%rcx,%rax,8)
	addq $4, %rax
	jmp .Lclear_vec
.Lclear_tail:
	cmpq %rdi, %rax
	jae .Lclear_done
	vmovsd %xmm0, (%rcx,%rax,8)
	incq %rax
	jmp .Lclear_tail
.Lclear_done:
	testq %rsi, %rsi
	jz .Ldone

	# ---- row loop: rsi = remaining rows, rdx = current row of A ----
.Lrow:
	vxorpd %ymm2, %ymm2, %ymm2          # accumulates dot(A_row, p)
	vbroadcastsd (%r10), %ymm3          # broadcast r[i] to all lanes

	xorl %eax, %eax
.Lvec:
	cmpq %r11, %rax
	jae .Lvec_reduce
	# ymm4 = A[i][j..j+3]
	vmovups (%rdx,%rax,8), %ymm4
	# ymm5 = p[j..j+3]; ymm2 += A * p
	vmovups (%r9,%rax,8), %ymm5
	vmulpd %ymm4, %ymm5, %ymm5
	vaddpd %ymm5, %ymm2, %ymm2
	# s[j..j+3] += A * r[i]
	vmulpd %ymm3, %ymm4, %ymm5
	vaddpd (%rcx,%rax,8), %ymm5, %ymm5
	vmovups %ymm5, (%rcx,%rax,8)
	addq $4, %rax
	jmp .Lvec

.Lvec_reduce:
	# reduce 4-lane accumulator in ymm2 to a scalar in xmm2
	vextractf128 $1, %ymm2, %xmm4       # {d2, d3}
	vaddpd   %xmm4, %xmm2, %xmm2        # {d0+d2, d1+d3}
	vhaddpd  %xmm2, %xmm2, %xmm2        # low lane = total sum

.Lscalar:
	cmpq %rdi, %rax
	jae .Lscalar_done
	vmovsd (%rdx,%rax,8), %xmm4         # a = A[i][j]
	# s[j] += a * r[i]
	vmulsd %xmm3, %xmm4, %xmm5
	vaddsd (%rcx,%rax,8), %xmm5, %xmm5
	vmovsd %xmm5, (%rcx,%rax,8)
	# sum   += a * p[j]
	vmulsd (%r9,%rax,8), %xmm4, %xmm4
	vaddsd %xmm4, %xmm2, %xmm2
	incq %rax
	jmp .Lscalar

.Lscalar_done:
	vmovsd %xmm2, (%r8)                 # q[i] = sum
	leaq (%rdx,%rdi,8), %rdx            # advance A to next row (8*m bytes)
	addq $8, %r10                       # advance r
	addq $8, %r8                        # advance q
	decq %rsi
	jnz .Lrow

.Ldone:
	vzeroupper
	ret
	.size bicg, .-bicg
