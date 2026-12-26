# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
# Computes s = A^T r (length m) and q = A p (length n),
# where A is n x m row-major (A[i*m + j]).
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no AVX-512), no function calls.

    .text
    .globl  bicg
    .p2align 4
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp on entry) = r
    # After 6 pushes, 7th argument (r) is at 56(%rsp).
    mov     %rdi, %r12              # r12 = m
    mov     %rsi, %r13              # r13 = n
    mov     %rcx, %r14              # r14 = s (base)
    mov     %r8,  %r15              # r15 = q (base)
    mov     %r9,  %rbp              # rbp = p (base)
    mov     56(%rsp), %r9           # r9  = r (base)
    mov     %rdx, %rbx              # rbx = A (current row pointer)

    # ---------------- zero s (m doubles) ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %r12, %rax
    shr     $2, %rax                # number of full 4-double vectors
    mov     %r14, %rcx
.Lzs_vec:
    test    %rax, %rax
    jz      .Lzs_tail
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    dec     %rax
    jnz     .Lzs_vec
.Lzs_tail:
    mov     %r12, %rax
    and     $3, %rax                # m % 4
    jz      .Lzq
.Lzs_scal:
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzs_scal

    # ---------------- zero q (n doubles) ----------------
.Lzq:
    mov     %r13, %rax
    shr     $2, %rax
    mov     %r15, %rcx
.Lzq_vec:
    test    %rax, %rax
    jz      .Lzq_tail
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    dec     %rax
    jnz     .Lzq_vec
.Lzq_tail:
    mov     %r13, %rax
    and     $3, %rax
    jz      .Lmain
.Lzq_scal:
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzq_scal

    # ---------------- main loop over rows ----------------
.Lmain:
    mov     %r13, %r10              # r10 = rows remaining
.Lrow_loop:
    # ymm2 = broadcast r[i]
    vmovsd  (%r9), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # tail element count for this row (constant across rows, cheap to recompute)
    mov     %r12, %r11
    and     $3, %r11

    # dot-product partial accumulator
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %edi, %edi              # byte offset within the row

    mov     %r12, %rax
    shr     $2, %rax                # vector iterations

.Lvec_loop:
    test    %rax, %rax
    jz      .Lvec_done
    vmovupd (%rbx,%rdi), %ymm0     # ymm0 = A[i][j..j+3]
    vmovupd (%rbp,%rdi), %ymm1     # ymm1 = p[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = a * p
    vaddpd  %ymm1, %ymm3, %ymm3    # accumulate dot partials
    vmulpd  %ymm2, %ymm0, %ymm1    # ymm1 = a * r[i]
    vmovupd (%r14,%rdi), %ymm0     # ymm0 = s[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0    # s += a * r[i]
    vmovupd %ymm0, (%r14,%rdi)
    add     $32, %rdi
    dec     %rax
    jnz     .Lvec_loop

.Lvec_done:
    # horizontal reduce ymm3 -> xmm4 (scalar dot partial)
    vextractf128 $1, %ymm3, %xmm0  # xmm0 = [d2, d3]
    vaddpd  %xmm3, %xmm0, %xmm0    # xmm0 = [d0+d2, d1+d3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [d1+d3, ...]
    vaddsd  %xmm1, %xmm0, %xmm4    # xmm4 = dot partial sum

    # scalar tail (m % 4 elements): add into dot, and into s
.Ltail_loop:
    test    %r11, %r11
    jz      .Lstore_q
    vmovsd  (%rbx,%rdi), %xmm0     # a = A[i][j]
    vmovsd  (%rbp,%rdi), %xmm1     # p[j]
    vmulsd  %xmm0, %xmm1, %xmm1    # a * p[j]
    vaddsd  %xmm1, %xmm4, %xmm4    # accumulate dot
    vmulsd  %xmm2, %xmm0, %xmm5    # a * r[i]
    vmovsd  (%r14,%rdi), %xmm6     # s[j]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%rdi)
    add     $8, %rdi
    dec     %r11
    jnz     .Ltail_loop

.Lstore_q:
    vmovsd  %xmm4, (%r15)          # q[i] = dot(A row i, p)
    add     $8, %r15
    lea     (%rbx,%r12,8), %rbx    # advance A to next row
    add     $8, %r9                # advance r
    dec     %r10
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
