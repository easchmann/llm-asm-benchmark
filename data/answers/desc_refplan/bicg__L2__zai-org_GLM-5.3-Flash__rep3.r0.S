    .text
    .globl  bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
bicg:
    mov     r10, [rsp + 8]          # r10 = r
    vmovsd  xmm0, xmm0, xmm0        # xmm0 = 0.0

    # ---- clear s (output, contents undefined on entry) ----
    mov     rax, rdi
.Lclear:
    vmovsd  [rcx + rax*8 - 8], xmm0
    dec     rax
    jnz     .Lclear

    # r11 = number of columns processed 4 at a time = m & -4
    mov     r11, rdi
    and     r11, -4

    # ---- main loop over the n rows of A ----
.Lrow:
    vpxor   ymm2, ymm2, ymm2        # ymm2 = partial sum of A[i][:]*p
    vmovsd  xmm3, [r10]             # xmm3 = r[i]
    vbroadcastsd ymm3, xmm3          # ymm3 = r[i] in all lanes
    xor     rax, rax                # rax = column index j
    test    r11, r11
    je      .Lscalar

.Lvec:
    vmovupd ymm4, [rdx + rax*8]      # ymm4 = A[i][j..j+3]
    vmovupd ymm5, [r9 + rax*8]       # ymm5 = p[j..j+3]
    vmulpd  ymm5, ymm4, ymm5         # A[i][j..j+3] * p[j..j+3]
    vaddpd  ymm2, ymm2, ymm5         # accumulate q[i] partial sum
    vmovupd ymm5, [rcx + rax*8]      # ymm5 = s[j..j+3]
    vmulpd  ymm6, ymm4, ymm3         # A[i][j..j+3] * r[i]
    vaddpd  ymm5, ymm5, ymm6         # accumulate A^T r into s
    vmovupd [rcx + rax*8], ymm5
    add     rax, 4
    cmp     rax, r11
    jb      .Lvec

.Lscalar:
    cmp     rax, rdi
    jae     .Lrowend
    vmovsd  xmm4, [rdx + rax*8]      # A[i][j]
    vmovsd  xmm5, [r9 + rax*8]       # p[j]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm4         # accumulate q[i] partial sum
    vmovsd  xmm5, [rcx + rax*8]      # s[j]
    vmulsd  xmm5, xmm5, xmm3         # A[i][j] * r[i]
    vaddsd  xmm5, xmm5, xmm4         # accumulate A^T r into s
    vmovsd  [rcx + rax*8], xmm5
    inc     rax
    jmp     .Lscalar

.Lrowend:
    # reduce ymm2 (4 doubles) to a scalar sum
    vextractf128 xmm0, ymm2, 0x1
    vaddpd  xmm0, xmm0, xmm2         # low 128 bits of ymm2
    vunpckhpd xmm1, xmm0, xmm0       # xmm1 = high lane of xmm0
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [r8], xmm0               # q[i] = sum

    # advance pointers for next row
    lea     rdx, [rdx + rdi*8]       # A row + 8*m bytes
    add     r10, 8                   # next r element
    add     r8, 8                    # next q element
    dec     rsi
    jnz     .Lrow

    vzeroupper
    ret
