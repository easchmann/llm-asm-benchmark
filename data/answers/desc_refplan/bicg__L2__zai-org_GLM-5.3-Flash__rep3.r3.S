    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    mov     8(%rsp), %r10           # %r10 = r

    vxorpd  %xmm0, %xmm0, %xmm0    # %xmm0 = 0.0

    # ---- clear s (output, contents undefined on entry) ----
    mov     %rdi, %rax
.Lclear:
    vmovsd  %xmm0, -8(%rcx,%rax,8)
    dec     %rax
    jnz     .Lclear

    # %r11 = number of columns processed 4 at a time = m & -4
    mov     %rdi, %r11
    and     $-4, %r11

    # ---- main loop over the n rows of A ----
.Lrow:
    vpxor   %ymm2, %ymm2, %ymm2    # %ymm2 = partial sum of A[i][:]*p (vector part)
    vpxor   %xmm7, %xmm7, %xmm7    # %xmm7 = partial sum of A[i][:]*p (scalar tail)
    vbroadcastsd (%r10), %ymm3     # %ymm3 = r[i] in all lanes
    xor     %eax, %eax             # %rax = column index j
    test    %r11, %r11
    je      .Lscalar

.Lvec:
    vmovupd (%rdx,%rax,8), %ymm4   # %ymm4 = A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5    # %ymm5 = p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5    # A[i][j..j+3] * p[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2    # accumulate q[i] partial sum
    vmulpd  %ymm3, %ymm4, %ymm6    # A[i][j..j+3] * r[i]
    vmovupd (%rcx,%rax,8), %ymm5   # %ymm5 = s[j..j+3]
    vaddpd  %ymm6, %ymm5, %ymm5    # s[j..j+3] + A[i][j..j+3]*r[i]
    vmovupd %ymm5, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lvec

.Lscalar:
    cmp     %rdi, %rax
    jae     .Lrowend
    vmovsd  (%rdx,%rax,8), %xmm4   # %xmm4 = A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5    # %xmm5 = p[j]
    vmulsd  %xmm5, %xmm4, %xmm5    # %xmm5 = A[i][j] * p[j]
    vaddsd  %xmm5, %xmm7, %xmm7    # accumulate q[i] tail partial sum
                                   # (kept out of %ymm2: vaddsd would
                                   # zero %ymm2's upper lanes)
    vmulsd  %xmm3, %xmm4, %xmm4    # %xmm4 = A[i][j] * r[i]
    vmovsd  (%rcx,%rax,8), %xmm5   # %xmm5 = s[j]
    vaddsd  %xmm4, %xmm5, %xmm5    # s[j] + A[i][j]*r[i]
    vmovsd  %xmm5, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lscalar

.Lrowend:
    # reduce %ymm2 (4 doubles) + %xmm7 (tail) to q[i] = sum_j A[i][j]*p[j]
    vextractf128 $1, %ymm2, %xmm0  # %xmm0 = lanes 2,3
    vaddpd  %xmm0, %xmm2, %xmm0    # %xmm0 = [l0+l2, l1+l3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # %xmm1 = l1+l3
    vaddsd  %xmm1, %xmm0, %xmm0    # l0+l1+l2+l3
    vaddsd  %xmm7, %xmm0, %xmm0    # + scalar tail sum
    vmovsd  %xmm0, (%r8)           # q[i] = sum

    # advance pointers for next row
    lea     (%rdx,%rdi,8), %rdx    # A row + 8*m bytes
    add     $8, %r10               # next r element
    add     $8, %r8                # next q element
    dec     %rsi
    jnz     .Lrow

    vzeroupper
    ret

    .size   bicg, . - bicg
