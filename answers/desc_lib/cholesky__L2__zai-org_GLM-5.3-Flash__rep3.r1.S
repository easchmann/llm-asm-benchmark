# cholesky.S
# long cholesky(long n, double *A)
# In-place Cholesky factorization A = L*L^T (lower triangular stored in A).
# Row-major: A[i*n + j].  Only elements with i >= j are read.
# Returns 0 on success, or k+1 for the smallest k such that the leading
# (k+1)x(k+1) submatrix is not positive definite.

    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r12 = n, r13 = A base
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rsi, %r15          # r15 = rowI = A + i*n  (starts at i = 0)
    mov     %rsi, %rcx          # rcx = rowJ = A + j*n  (starts at j = 0)
    xor     %ebx, %ebx          # rbx = j = 0
    xor     %r14d, %r14d        # r14 = i = 0

# ------------------------------------------------------------------
# j-loop: for j = 0 .. i
# sum = A_ij - sum_{k<j} A_ik * A_jk
# ------------------------------------------------------------------
jloop:
    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator of products
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator for remainder
    xor     %eax, %eax              # rax = k
    mov     %rbx, %r8
    and     $-4, %r8                # r8 = j & ~3  (vector part length)

vloop:                              # k-multiples-of-4 part: SIMD
    cmp     %r8, %rax
    jae     .Lrem
    vmovupd (%r15,%rax,8), %ymm0    # rowI[k .. k+3]
    vmulpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3     # acc += prod
    add     $4, %rax
    jmp     vloop

.Lrem:                              # scalar remainder: k = r8 .. j-1
    cmp     %rbx, %rax
    jae     .Lpdone
    movsd   (%r15,%rax,8), %xmm0
    mulsd   (%rcx,%rax,8), %xmm0
    addsd   %xmm0, %xmm5
    inc     %rax
    jmp     .Lrem

.Lpdone:
    # horizontal sum of ymm3 -> xmm1, add scalar part
    vextractf128 $1, %ymm3, %xmm1
    addpd   %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    addsd   %xmm5, %xmm1
    # sum = A_ij - P
    movsd   (%r15,%rbx,8), %xmm0
    subsd   %xmm1, %xmm0

    # j == i ?
    cmp     %rbx, %r14
    je      .Ldiag

# ---- off-diagonal: A_ij = sum / L_jj ----
    movsd   (%rcx,%rbx,8), %xmm2    # L_jj  (= A[j*n + j])
    vdivsd  %xmm2, %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)

.Ljnext:
    lea     (%rcx,%r12,8), %rcx     # rowJ += n  (next row)
    inc     %rbx                    # j++
    cmp     %r14, %rbx
    jbe     jloop                   # continue while j <= i

    # ---- end of row i ----
    inc     %r14                    # i++
    lea     (%r15,%r12,8), %r15     # rowI += n
    mov     %r13, %rcx              # rowJ = A
    xor     %ebx, %ebx              # j = 0
    cmp     %r12, %r14
    jb      jloop                   # continue while i < n
    xor     %eax, %eax              # return 0
    jmp     .Lout

# ---- diagonal: check sum > 0, A_ii = sqrt(sum) ----
.Ldiag:
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0            # compare sum with 0.0
    jp      .Lfail                  # NaN -> not positive definite
    jbe     .Lfail                  # sum <= 0 -> not positive definite
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)
    jmp     .Ljnext                 # j == i, so loop exits there

.Lfail:
    lea     1(%rbx), %rax           # return j+1 (== i+1 == k+1)

.Lout:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   cholesky, .-cholesky
