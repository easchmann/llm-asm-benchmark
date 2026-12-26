# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp+8]

    .text
    .globl bicg
bicg:
    mov     8(%rsp), %r10           # r10 = r

    # ---- clear s (m doubles) ----
    vxorps  %ymm0, %ymm0, %ymm0
    mov     %rdi, %r11
    and     $-4, %r11               # r11 = m & ~3
    xor     %eax, %eax
.Lclear_vec:
    cmp     %r11, %rax
    jae     .Lclear_tail
    vmovups %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lclear_vec
.Lclear_tail:
    cmp     %rdi, %rax
    jae     .Lrows
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lclear_tail

    # ---- main loop over rows ----
.Lrows:
    vxorps  %ymm2, %ymm2, %ymm2     # dot product accumulator
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] (double)
    xor     %eax, %eax

.Lrow_vec:
    cmp     %r11, %rax
    jae     .Lrow_reduce
    vmovups (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5   # A * p[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2     # accumulate dot product
    vmulpd  %ymm3, %ymm4, %ymm5     # A * r[i]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5  # s += A * r[i]
    vmovups %ymm5, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lrow_vec

.Lrow_reduce:
    vxorps  %xmm1, %xmm1, %xmm1     # scalar tail dot accumulator
    cmp     %rdi, %rax
    jae     .Lstore_q

.Lrow_tail:
    vmovsd  (%rdx,%rax,8), %xmm4    # a = A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5     # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5     # a * p[j]
    vaddsd  %xmm5, %xmm1, %xmm1     # sum += a * p[j]
    vmulsd  %xmm3, %xmm4, %xmm5     # a * r[i]
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)    # s[j] += a * r[i]
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lrow_tail

.Lstore_q:
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = [s2, s3] (high 2 doubles)
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # both lanes = total horizontal sum
    vaddsd  %xmm1, %xmm0, %xmm0     # add scalar-tail contribution
    vmovsd  %xmm0, (%r8)            # q[i] = sum

    lea     (%rdx,%rdi,8), %rdx     # advance A to next row (8*m bytes)
    add     $8, %r10                # advance r
    add     $8, %r8                 # advance q
    dec     %rsi
    jnz     .Lrows

    vzeroupper
    ret
    .section .note.GNU-stack,"",@progbits
