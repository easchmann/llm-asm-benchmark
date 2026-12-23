# long cholesky(long n, double *A)
#   rdi = n, rsi = A  ->  rax = 0 on success, j+1 on failure at column j
#
# In-place Cholesky (lower triangular, row-major n x n).
# Inner dot products are vectorized 4 doubles at a time with AVX; only
# AVX/AVX2/SSE2 instructions are used (no FMA, no AVX-512).

    .text
    .globl cholesky
    .type   cholesky, @function
cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8                   # n
    test    %r8, %r8
    jle     .Lret0                      # n <= 0 -> nothing to do

    mov     %r8, %r9
    shl     $3, %r9                     # r9 = row stride in bytes = 8*n

    xor     %r10d, %r10d                # j = 0

# ============================ column loop ============================
.Lcol_loop:
    mov     %r10, %rax
    imul    %r9, %rax
    lea     (%rsi,%rax), %r11           # r11 = &A[j][0]

    # ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ----
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm8, %xmm8, %xmm8         # (ymm0, ymm8) = two 4-wide accumulators
    mov     %r10, %rcx                  # k count = j
    mov     %r11, %rdx                  # ptr = &A[j][0]

    sub     $8, %rcx
    js      .Ldiag_v4_pre
.Ldiag_v8:                              # 8 elements / iteration
    vmovupd (%rdx), %ymm1
    vmovupd 32(%rdx), %ymm2
    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm8, %ymm8
    add     $64, %rdx
    sub     $8, %rcx
    jns     .Ldiag_v8
.Ldiag_v4_pre:
    add     $8, %rcx                    # 0..7 remaining
    vaddpd  %ymm8, %ymm0, %ymm0

    cmp     $4, %rcx
    jl      .Ldiag_hsum
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rdx
    sub     $4, %rcx

.Ldiag_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2         # xmm2 = partial sum

    test    %rcx, %rcx
    jz      .Ldiag_done
.Ldiag_tail:                            # 0..3 scalar leftovers
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    add     $8, %rdx
    dec     %rcx
    jnz     .Ldiag_tail
.Ldiag_done:
    vmovsd  (%r11,%r10,8), %xmm3        # A[j][j]
    vsubsd  %xmm2, %xmm3, %xmm3         # d

    # ---- if (!(d > 0)) return j + 1  (also catches NaN) ----
    vxorpd  %xmm4, %xmm4, %xmm4
    vcmpgtsd %xmm4, %xmm3, %xmm5        # ordered compare d > 0.0
    vmovmskpd %xmm5, %eax
    test    $1, %eax
    jz      .Lfail

    vsqrtsd %xmm3, %xmm3, %xmm6         # xmm6 = A[j][j] = sqrt(d)
    vmovsd  %xmm6, (%r11,%r10,8)

    # ---- rows i = j+1 .. n-1 ----
    lea     1(%r10), %r12               # i
    cmp     %r8, %r12
    jge     .Lnext_col

    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%rsi,%rax), %r13           # r13 = &A[i][0]

.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm8, %xmm8, %xmm8
    mov     %r10, %rcx                  # k count = j
    mov     %r13, %rdx                  # pi = &A[i][0]
    mov     %r11, %r14                  # pj = &A[j][0]

    sub     $8, %rcx
    js      .Lrow_v4_pre
.Lrow_v8:
    vmovupd (%rdx), %ymm1
    vmovupd 32(%rdx), %ymm2
    vmulpd  (%r14), %ymm1, %ymm1
    vmulpd  32(%r14), %ymm2, %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm8, %ymm8
    add     $64, %rdx
    add     $64, %r14
    sub     $8, %rcx
    jns     .Lrow_v8
.Lrow_v4_pre:
    add     $8, %rcx
    vaddpd  %ymm8, %ymm0, %ymm0

    cmp     $4, %rcx
    jl      .Lrow_hsum
    vmovupd (%rdx), %ymm1
    vmulpd  (%r14), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rdx
    add     $32, %r14
    sub     $4, %rcx

.Lrow_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2

    test    %rcx, %rcx
    jz      .Lrow_dot_done
.Lrow_tail:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%r14), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    add     $8, %rdx
    add     $8, %r14
    dec     %rcx
    jnz     .Lrow_tail
.Lrow_dot_done:
    vmovsd  (%r13,%r10,8), %xmm1        # A[i][j]
    vsubsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm6, %xmm1, %xmm1         # / A[j][j]
    vmovsd  %xmm1, (%r13,%r10,8)

    add     %r9, %r13                   # next row
    inc     %r12
    cmp     %r8, %r12
    jl      .Lrow_loop

.Lnext_col:
    inc     %r10
    cmp     %r8, %r10
    jl      .Lcol_loop

.Lret0:
    xor     %eax, %eax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

.Lfail:
    lea     1(%r10), %rax               # j + 1
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
