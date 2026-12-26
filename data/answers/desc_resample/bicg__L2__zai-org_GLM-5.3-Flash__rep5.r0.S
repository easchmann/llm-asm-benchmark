# bicg: s = A^T r, q = A p
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# A is n x m row-major: A[i*m + j]
# q[i] = sum_j A[i*m+j] * p[j]      (row i of A dot p)
# s[j] = sum_i A[i*m+j] * r[i]      (column j of A dot r)
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX (no FMA, no AVX-512).

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    pushq %rbx
    pushq %r12
    # stack: 0(%rsp)=saved r12, 8(%rsp)=saved rbx, 16(%rsp)=retaddr,
    #        24(%rsp) = 7th argument = r
    movq 24(%rsp), %r10           # r10 = r pointer

    # rbx = (m & ~3) * 8  -> byte limit for vectorized inner loop
    movq %rdi, %rbx
    andq $-4, %rbx
    shlq $3, %rbx
    # r12 = m * 8        -> byte limit for scalar tail / row stride
    movq %rdi, %r12
    shlq $3, %r12

    # ---- zero s (m doubles at rcx) ----
    vxorpd %xmm7, %xmm7, %xmm7
    xorl  %eax, %eax
.Lzero_s:
    cmpq  %rdi, %rax
    jae   .Lzero_s_done
    vmovsd %xmm7, (%rcx,%rax,8)
    addq  $1, %rax
    jmp   .Lzero_s
.Lzero_s_done:

    # ---- zero q (n doubles at r8); rsi still holds n ----
    xorl  %eax, %eax
.Lzero_q:
    cmpq  %rsi, %rax
    jae   .Lzero_q_done
    vmovsd %xmm7, (%r8,%rax,8)
    addq  $1, %rax
    jmp   .Lzero_q
.Lzero_q_done:

    # ---- main loop over rows i = 0 .. n-1 ----
.Lrow:
    vxorpd  %xmm0, %xmm0, %xmm0   # ymm0 = dot-product accumulator (q[i])
    vbroadcastsd (%r10), %ymm1    # ymm1 = r[i] broadcast to all lanes
    xorl    %eax, %eax            # rax  = byte offset j*8 into the row

.Lvec:
    cmpq  %rbx, %rax              # full 4-double blocks done?
    jae   .Ltail
    vmovupd (%rdx,%rax), %ymm2    # ymm2 = A[i][j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm3   # ymm3 = A * r_i
    vaddpd  (%rcx,%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)    # s[j .. j+3] += A * r_i
    vmovupd (%r9,%rax), %ymm4     # ymm4 = p[j .. j+3]
    vmulpd  %ymm4, %ymm2, %ymm5   # ymm5 = A * p
    vaddpd  %ymm5, %ymm0, %ymm0   # accumulate dot product
    addq  $32, %rax
    jmp   .Lvec

.Ltail:
    cmpq  %r12, %rax              # all m columns processed?
    jae   .Lrow_done
    vmovsd (%rdx,%rax), %xmm2     # xmm2 = A[i][j]
    vmulsd %xmm1, %xmm2, %xmm3    # xmm3 = A * r_i   (xmm1 lane0 = r[i])
    vaddsd (%rcx,%rax), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax)     # s[j] += A * r_i
    vmulsd (%r9,%rax), %xmm2, %xmm4  # xmm4 = A * p[j]
    vaddsd %xmm4, %xmm0, %xmm0    # accumulate dot product
    addq  $8, %rax
    jmp   .Ltail

.Lrow_done:
    # horizontal sum of ymm0 -> q[i]
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    addq  $8, %r8                 # next q element
    addq  %r12, %rdx              # advance A to next row (m doubles)
    addq  $8, %r10                # next r element
    decq  %rsi                    # one row fewer
    jnz   .Lrow

    vzeroupper
    popq  %r12
    popq  %rbx
    ret
    .size bicg, .-bicg
