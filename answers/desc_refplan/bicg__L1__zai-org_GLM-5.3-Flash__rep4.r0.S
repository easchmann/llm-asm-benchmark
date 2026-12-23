# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp+8]

    .text
    .globl bicg
bicg:
    mov     r10, [rsp+8]            # r10 = r

    # ---- clear s (m doubles) ----
    vxorps  ymm0, ymm0, ymm0
    mov     r11, rdi
    and     r11, -4                 # r11 = m & ~3
    xor     eax, eax
.Lclear_vec:
    cmp     rax, r11
    jae     .Lclear_tail
    vmovups [rcx+rax*8], ymm0
    add     rax, 4
    jmp     .Lclear_vec
.Lclear_tail:
    cmp     rax, rdi
    jae     .Lrows
    vmovsd  [rcx+rax*8], xmm0
    inc     rax
    jmp     .Lclear_tail

    # ---- main loop over rows ----
.Lrows:
    vxorps  ymm2, ymm2, ymm2        # dot product accumulator
    vbroadcastss ymm3, dword ptr [r10]   # ymm3 = r[i]
    xor     eax, eax

.Lrow_vec:
    cmp     rax, r11
    jae     .Lrow_reduce
    vmovups ymm4, [rdx+rax*8]       # A[i][j..j+3]
    vmulps  ymm5, ymm4, [r9+rax*8]  # A * p[j..j+3]
    vaddps  ymm2, ymm2, ymm5        # accumulate dot product
    vmulps  ymm5, ymm4, ymm3        # A * r[i]
    vaddps  ymm5, ymm5, [rcx+rax*8] # s += A * r[i]
    vmovups [rcx+rax*8], ymm5
    add     rax, 4
    jmp     .Lrow_vec

.Lrow_reduce:
    vxorps  xmm1, xmm1, xmm1        # scalar tail dot accumulator
    cmp     rax, rdi
    jae     .Lstore_q

.Lrow_tail:
    vmovsd  xmm4, [rdx+rax*8]       # a = A[i][j]
    vmovsd  xmm5, [r9+rax*8]        # p[j]
    vmulsd  xmm5, xmm5, xmm4        # a * p[j]
    vaddsd  xmm1, xmm1, xmm5        # sum += a * p[j]
    vmulsd  xmm5, xmm4, xmm3        # a * r[i]
    vaddsd  xmm5, xmm5, [rcx+rax*8]
    vmovsd  [rcx+rax*8], xmm5       # s[j] += a * r[i]
    inc     rax
    cmp     rax, rdi
    jb      .Lrow_tail

.Lstore_q:
    vextractf128 xmm0, ymm2, 1      # high 2 doubles
    vaddpd  xmm0, xmm0, xmm2        # pairwise add with low 2
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0        # full horizontal sum
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [r8], xmm0              # q[i] = sum

    lea     rdx, [rdx+rdi*8]        # advance A to next row (8*m bytes)
    add     r10, 8                  # advance r
    add     r8, 8                   # advance q
    dec     rsi
    jnz     .Lrows

    vzeroupper
    ret
    .section .note.GNU-stack,"",@progbits
