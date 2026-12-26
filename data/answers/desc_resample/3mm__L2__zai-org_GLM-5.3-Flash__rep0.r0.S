# ----------------------------------------------------------------------------
# mm3 -- G = (A*B)*(C*D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   A : ni x nk,  B : nk x nj  ->  E = A*B   (ni x nj, scratch)
#   C : nj x nm,  D : nm x nl  ->  F = C*D   (nj x nl, scratch)
#   G = E*F      (ni x nl, output; fully written)
#
# All matrices row-major. Uses AVX (256-bit) for 4-column blocks of the
# output rows, plus a scalar loop for remainder columns (avoids OOB access).
# ----------------------------------------------------------------------------

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 5
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    # spill scalar arguments into our frame
    mov     %rdi, 0(%rsp)        # ni
    mov     %rsi, 8(%rsp)        # nj
    mov     %rdx, 16(%rsp)       # nk
    mov     %rcx, 24(%rsp)       # nl
    mov     %r8,  32(%rsp)       # nm
    mov     %r9,  40(%rsp)       # E
    # stack args: 120(%rsp)=A, 128(%rsp)=B, 136(%rsp)=F,
    #             144(%rsp)=C, 152(%rsp)=D, 160(%rsp)=G

# ===========================================================================
# Step 1:  E = A * B     (ni x nk) * (nk x nj) -> ni x nj
#   For each row i of E:  E[i][:] = sum_k A[i][k] * B[k][:]
# ===========================================================================
    mov     120(%rsp), %rax
    mov     %rax, %rbp           # rbp = rowA (A + i*nk)
    mov     128(%rsp), %r10      # r10 = B base
    mov     %r9,  %rbx           # rbx = rowE (E + i*nj)
    imul    $8, %rsi, %r13       # r13 = nj * 8   (B row stride / E row stride)
    mov     0(%rsp), %rdi        # rdi = ni
    # rsi = nj
    xor     %r11d, %r11d         # i = 0
.Lrow1:
    xor     %ecx, %ecx           # rcx = pb (column block base)
.Lblk1:
    mov     %rsi, %r8
    sub     %rcx, %r8
    cmp     $4, %r8
    jb      .Ltail1
    # ---- 4-wide block: E[i][pb..pb+3] = sum_k A[i][k] * B[k][pb..pb+3]
    vxorpd  %ymm0, %ymm0, %ymm0
    lea     (%r10,%rcx,8), %r14  # r14 = &B[0][pb]
    mov     16(%rsp), %r12       # r12 = nk
    xor     %edx, %edx           # k = 0
.Lk1:
    vbroadcastsd (%rbp,%rdx,8), %ymm1
    vmulpd  (%r14), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r13, %r14
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lk1
    vmovupd %ymm0, (%rbx,%rcx,8)
    add     $4, %rcx
    jmp     .Lblk1
.Ltail1:
    cmp     %rsi, %rcx
    jae     .Lnext1
    # ---- scalar remainder column
    vxorpd  %xmm0, %xmm0, %xmm0
    lea     (%r10,%rcx,8), %r14
    mov     16(%rsp), %r12
    xor     %edx, %edx
.Lsk1:
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  (%r14), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     %r13, %r14
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lsk1
    vmovsd  %xmm0, (%rbx,%rcx,8)
    inc     %rcx
    jmp     .Lblk1
.Lnext1:
    inc     %r11
    lea     (%rbx,%r13), %rbx        # rowE += nj
    mov     16(%rsp), %r12           # nk
    lea     (%rbp,%r12,8), %rbp      # rowA += nk
    cmp     %rdi, %r11
    jb      .Lrow1

# ===========================================================================
# Step 2:  F = C * D     (nj x nm) * (nm x nl) -> nj x nl
#   For each row j of F:  F[j][:] = sum_m C[j][m] * D[m][:]
# ===========================================================================
    mov     144(%rsp), %r9       # r9  = C base
    mov     152(%rsp), %r10      # r10 = D base
    mov     136(%rsp), %rbx      # rbx = rowF (F + j*nl)
    mov     8(%rsp),  %rdi       # rdi = nj
    mov     24(%rsp), %rsi       # rsi = nl
    mov     32(%rsp), %r12       # r12 = nm
    imul    $8, %rsi, %r13       # r13 = nl * 8  (D row stride / F row stride)
    mov     %r9, %rbp            # rbp = rowC (C + j*nm)
    xor     %r11d, %r11d         # j = 0
.Lrow2:
    xor     %ecx, %ecx
.Lblk2:
    mov     %rsi, %r8
    sub     %rcx, %r8
    cmp     $4, %r8
    jb      .Ltail2
    vxorpd  %ymm0, %ymm0, %ymm0
    lea     (%r10,%rcx,8), %r14  # r14 = &D[0][pb]
    xor     %edx, %edx           # m = 0
.Lm2:
    vbroadcastsd (%rbp,%rdx,8), %ymm1
    vmulpd  (%r14), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r13, %r14
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lm2
    vmovupd %ymm0, (%rbx,%rcx,8)
    add     $4, %rcx
    jmp     .Lblk2
.Ltail2:
    cmp     %rsi, %rcx
    jae     .Lnext2
    vxorpd  %xmm0, %xmm0, %xmm0
    lea     (%r10,%rcx,8), %r14
    xor     %edx, %edx
.Lsm2:
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  (%r14), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     %r13, %r14
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lsm2
    vmovsd  %xmm0, (%rbx,%rcx,8)
    inc     %rcx
    jmp     .Lblk2
.Lnext2:
    inc     %r11
    lea     (%rbp,%r12,8), %rbp      # rowC += nm
    lea     (%rbx,%r13), %rbx        # rowF += nl
    cmp     %rdi, %r11
    jb      .Lrow2

# ===========================================================================
# Step 3:  G = E * F     (ni x nj) * (nj x nl) -> ni x nl
#   For each row i of G:  G[i][:] = sum_j E[i][j] * F[j][:]
# ===========================================================================
    mov     160(%rsp), %rax      # rax = rowG (G + i*nl)
    mov     40(%rsp),  %rbx      # rbx = rowE (E + i*nj)
    mov     136(%rsp), %r10      # r10 = F base
    mov     0(%rsp),   %rdi      # rdi = ni
    mov     24(%rsp),  %rsi      # rsi = nl
    mov     8(%rsp),   %r12      # r12 = nj
    imul    $8, %rsi, %r13       # r13 = nl * 8  (F row stride / G row stride)
    imul    $8, %r12, %r14       # r14 = nj * 8  (E row stride)
    xor     %r11d, %r11d         # i = 0
.Lrow3:
    xor     %ecx, %ecx
.Lblk3:
    mov     %rsi, %r8
    sub     %rcx, %r8
    cmp     $4, %r8
    jb      .Ltail3
    vxorpd  %ymm0, %ymm0, %ymm0
    lea     (%r10,%rcx,8), %r15  # r15 = &F[0][pb]
    xor     %edx, %edx           # j = 0
.Lj3:
    vbroadcastsd (%rbx,%rdx,8), %ymm1
    vmulpd  (%r15), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r13, %r15
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lj3
    vmovupd %ymm0, (%rax,%rcx,8)
    add     $4, %rcx
    jmp     .Lblk3
.Ltail3:
    cmp     %rsi, %rcx
    jae     .Lnext3
    vxorpd  %xmm0, %xmm0, %xmm0
    lea     (%r10,%rcx,8), %r15
    xor     %edx, %edx
.Lsj3:
    vmovsd  (%rbx,%rdx,8), %xmm2
    vmulsd  (%r15), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     %r13, %r15
    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lsj3
    vmovsd  %xmm0, (%rax,%rcx,8)
    inc     %rcx
    jmp     .Lblk3
.Lnext3:
    inc     %r11
    lea     (%rbx,%r14), %rbx        # rowE += nj
    lea     (%rax,%r13), %rax        # rowG += nl
    cmp     %rdi, %r11
    jb      .Lrow3

    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm3, .-mm3
