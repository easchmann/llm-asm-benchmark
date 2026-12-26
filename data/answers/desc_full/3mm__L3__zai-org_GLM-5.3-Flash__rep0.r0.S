    .text
    .globl  mm3

# ------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes  G = (A*B) * (C*D)
# using E as scratch for A*B and F as scratch for C*D.
#
# Register mapping at entry (System V):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F,
#   32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G   (offsets relative to entry rsp)
# ------------------------------------------------------------------
mm3:
    push    %rdi                  # ni
    push    %rsi                  # nj
    push    %rcx                  # nl
    push    %r9                   # E
    push    %r8                   # nm
    # Stack (relative to current rsp):
    #   0(%rsp) = nm,  8(%rsp) = E,  16(%rsp) = nl, 24(%rsp) = nj,
    #  32(%rsp) = ni, 48(%rsp) = A, 56(%rsp) = B,  64(%rsp) = F,
    #  72(%rsp) = C, 80(%rsp) = D, 88(%rsp) = G

    # ---- E = A * B : m=ni, p=nk, n=nj, X=A, Y=B, Z=E ----
    mov     %rdx, %rsi            # p = nk
    mov     24(%rsp), %rdx        # n = nj
    mov     48(%rsp), %rcx        # X = A
    mov     56(%rsp), %r8         # Y = B
    mov     8(%rsp),  %r9         # Z = E
    call    .Lmm_kernel

    # ---- F = C * D : m=nj, p=nm, n=nl, X=C, Y=D, Z=F ----
    mov     24(%rsp), %rdi        # m = nj
    mov     0(%rsp),  %rsi        # p = nm
    mov     16(%rsp), %rdx        # n = nl
    mov     72(%rsp), %rcx        # X = C
    mov     80(%rsp), %r8         # Y = D
    mov     64(%rsp), %r9         # Z = F
    call    .Lmm_kernel

    # ---- G = E * F : m=ni, p=nj, n=nl, X=E, Y=F, Z=G ----
    mov     32(%rsp), %rdi        # m = ni
    mov     24(%rsp), %rsi        # p = nj
    mov     16(%rsp), %rdx        # n = nl
    mov     8(%rsp),  %rcx        # X = E
    mov     64(%rsp), %r8         # Y = F
    mov     88(%rsp), %r9         # Z = G
    call    .Lmm_kernel

    add     $40, %rsp
    ret

# ------------------------------------------------------------------
# Local kernel:  Z = X * Y
#
# Inputs (System V register arguments):
#   rdi = m  (rows of X / Z)
#   rsi = p  (inner dimension; cols of X, rows of Y)
#   rdx = n  (cols of Y / Z)
#   rcx = X  (m x p, row-major)
#   r8  = Y  (p x n, row-major)
#   r9  = Z  (m x n, row-major, only written)
#
# Kernel register usage:
#   r12 = X base, r13 = Y base, r14 = Z base,
#   r15 = current Z row start, r10 = p, r11 = n,
#   rbx = i, rbp = k, rsi = j, r9 = Z element ptr,
#   r8  = Y row ptr, rcx = X element ptr, rax/rdx scratch
# ------------------------------------------------------------------
.Lmm_kernel:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    mov     %rdi, (%rsp)          # save m in stack slot
    mov     %rcx, %r12            # X base
    mov     %r8,  %r13            # Y base
    mov     %r9,  %r14            # Z base
    mov     %rsi, %r10            # p
    mov     %rdx, %r11            # n
    mov     %r14, %r15            # Z row start (current row)

    xor     %ebx, %ebx            # i = 0
.Lmm_i:
    # X row pointer: rcx = X + (i * p) * 8  (running pointer, advances by k)
    mov     %r10, %rax
    imul    %rbx, %rax
    lea     (%r12,%rax,8), %rcx

    # Zero the i-th row of Z (r15 = row start, r9 = running ptr, rax = counter)
    mov     %r15, %r9
    mov     %r11, %rax
    vxorpd  %ymm1, %ymm1, %ymm1
.Lmm_zero:
    cmp     $4, %rax
    jb      .Lmm_ztail
    vmovupd %ymm1, (%r9)
    add     $32, %r9
    sub     $4, %rax
    jmp     .Lmm_zero
.Lmm_ztail:
    test    %rax, %rax
    jz      .Lmm_zdone
    movq    $0, (%r9)
    add     $8, %r9
    dec     %rax
    jmp     .Lmm_ztail
.Lmm_zdone:

    xor     %ebp, %ebp            # k = 0
.Lmm_k:
    cmp     %r10, %rbp            # k < p ?
    jae     .Lmm_ikend

    # broadcast Xrow[k]
    vmovsd        (%rcx), %xmm0
    vbroadcastsd  %xmm0, %ymm0

    # Y row pointer: r8 = Y + k * n * 8
    mov     %r11, %rax
    imul    %rbp, %rax
    lea     (%r13,%rax,8), %r8

    # Z element pointer for this pass over the row
    mov     %r15, %r9
    xor     %esi, %esi            # j = 0 (in doubles)
.Lmm_j:
    cmp     %r11, %rsi
    jae     .Lmm_jend
    mov     %r11, %rax
    sub     %rsi, %rax            # remaining = n - j
    cmp     $4, %rax
    jb      .Lmm_jtail

    # 4-wide SIMD: Z[j..j+3] += xbcast * Y[k][j..j+3]
    vmovupd (%r9), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add     $32, %r9
    add     $32, %r8
    add     $4, %rsi
    jmp     .Lmm_j

.Lmm_jtail:
    test    %rax, %rax
    jz      .Lmm_jend
    # scalar tail (1 element at a time)
    vmovsd  (%r9), %xmm1
    vmovsd  (%r8), %xmm2
    vmulpd  %xmm2, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r9
    add     $8, %r8
    dec     %rax
    jmp     .Lmm_jtail

.Lmm_jend:
    add     $8, %rcx              # next X element (Xrow[k+1])
    inc     %rbp
    jmp     .Lmm_k

.Lmm_ikend:
    # advance Z row start by n doubles (8*n bytes)
    lea     (%r15,%r11,8), %r15
    inc     %rbx
    cmp     (%rsp), %rbx          # i < m ?
    jb      .Lmm_i

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
