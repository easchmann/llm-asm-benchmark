    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# s = A^T r   (length m)
# q = A p     (length n)
#
# Single pass over A: for each row i accumulate q[i] += A[i][j]*p[j]
# and s[j] += A[i][j]*r[i].

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13

    mov     16(%rbp), %r10          # r pointer (after push rbp: arg at 16(%rbp))

    # ---------- s[0..m-1] = 0 ----------
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rdi, %r11
    and     $-4, %r11
    je      .Lzs_tail
.Lzs_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lzs_loop
.Lzs_tail:
    cmp     %rdi, %rax
    jae     .Lzs_done
.Lzs_one:
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lzs_one
.Lzs_done:

    # ---------- row loop ----------
    mov     %rdx, %r11              # row pointer
    xor     %r12, %r12              # i
    mov     %rdi, %r13
    and     $-4, %r13               # m & ~3

.Lrow:
    vbroadcastsd (%r10,%r12,8), %ymm3   # r[i]
    vxorpd  %ymm2, %ymm2, %ymm2         # q accumulator
    xor     %rax, %rax                  # j
    test    %r13, %r13
    je      .Lrow_hsum

.Lvec:
    vmovupd (%r11,%rax,8), %ymm0        # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm1         # p[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2         # q += A*p

    vmulpd  %ymm3, %ymm0, %ymm0         # A*r[i]
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)        # s += A*r[i]

    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lvec

.Lrow_hsum:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

    cmp     %rdi, %rax
    jae     .Lrow_store

.Lscalar:
    vmovsd  (%r11,%rax,8), %xmm0        # A[i][j]
    vmovsd  (%r9,%rax,8), %xmm1         # p[j]
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2         # q += A*p

    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%rcx,%rax,8), %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)        # s += A*r[i]

    inc     %rax
    cmp     %rdi, %rax
    jb      .Lscalar

.Lrow_store:
    vmovsd  %xmm2, (%r8,%r12,8)         # q[i]

    lea     (%r11,%rdi,8), %r11         # next row
    inc     %r12
    cmp     %rsi, %r12
    jb      .Lrow

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
