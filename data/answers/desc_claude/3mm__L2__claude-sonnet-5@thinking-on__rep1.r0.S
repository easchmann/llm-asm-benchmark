    .text
    .globl mm3
    .type mm3, @function

mm3:
    # void mm3(long ni, long nj, long nk, long nl, long nm,
    #          double *E, const double *A, const double *B, double *F,
    #          const double *C, const double *D, double *G)
    #
    # Incoming registers: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    # Incoming stack (at entry, before any push):
    #   [rsp+8]=A  [rsp+16]=B  [rsp+24]=F  [rsp+32]=C  [rsp+40]=D  [rsp+48]=G
    #
    # Local stack layout (after "sub $96,%rsp"):
    #   0(%rsp)=ni   8(%rsp)=nj  16(%rsp)=nk  24(%rsp)=nl  32(%rsp)=nm
    #  40(%rsp)=E   48(%rsp)=A  56(%rsp)=B   64(%rsp)=F   72(%rsp)=C
    #  80(%rsp)=D   88(%rsp)=G

    sub     $96, %rsp

    mov     %rdi, 0(%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rdx, 16(%rsp)
    mov     %rcx, 24(%rsp)
    mov     %r8,  32(%rsp)
    mov     %r9,  40(%rsp)

    mov     104(%rsp), %rax
    mov     %rax, 48(%rsp)
    mov     112(%rsp), %rax
    mov     %rax, 56(%rsp)
    mov     120(%rsp), %rax
    mov     %rax, 64(%rsp)
    mov     128(%rsp), %rax
    mov     %rax, 72(%rsp)
    mov     136(%rsp), %rax
    mov     %rax, 80(%rsp)
    mov     144(%rsp), %rax
    mov     %rax, 88(%rsp)

    # ----------------------------------------------------------------
    # Loop 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
    # ----------------------------------------------------------------
    xor     %rax, %rax             # i = 0
.L1_i:
    cmp     0(%rsp), %rax
    jge     .L1_i_end
    xor     %rcx, %rcx             # j = 0
.L1_j:
    cmp     8(%rsp), %rcx
    jge     .L1_j_end
    pxor    %xmm0, %xmm0           # sum = 0
    xor     %rdx, %rdx             # k = 0
.L1_k:
    cmp     16(%rsp), %rdx
    jge     .L1_k_end
    mov     %rax, %r8
    imul    16(%rsp), %r8          # i*nk
    add     %rdx, %r8              # + k
    mov     48(%rsp), %r9          # A pointer
    movsd   (%r9,%r8,8), %xmm1     # A[i*nk+k]
    mov     %rdx, %r10
    imul    8(%rsp), %r10          # k*nj
    add     %rcx, %r10             # + j
    mov     56(%rsp), %r11         # B pointer
    movsd   (%r11,%r10,8), %xmm2   # B[k*nj+j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rdx
    jmp     .L1_k
.L1_k_end:
    mov     %rax, %r8
    imul    8(%rsp), %r8           # i*nj
    add     %rcx, %r8              # + j
    mov     40(%rsp), %r9          # E pointer
    movsd   %xmm0, (%r9,%r8,8)
    inc     %rcx
    jmp     .L1_j
.L1_j_end:
    inc     %rax
    jmp     .L1_i
.L1_i_end:

    # ----------------------------------------------------------------
    # Loop 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
    # ----------------------------------------------------------------
    xor     %rax, %rax             # j = 0
.L2_j:
    cmp     8(%rsp), %rax
    jge     .L2_j_end
    xor     %rcx, %rcx             # l = 0
.L2_l:
    cmp     24(%rsp), %rcx
    jge     .L2_l_end
    pxor    %xmm0, %xmm0           # sum = 0
    xor     %rdx, %rdx             # m = 0
.L2_m:
    cmp     32(%rsp), %rdx
    jge     .L2_m_end
    mov     %rax, %r8
    imul    32(%rsp), %r8          # j*nm
    add     %rdx, %r8              # + m
    mov     72(%rsp), %r9          # C pointer
    movsd   (%r9,%r8,8), %xmm1     # C[j*nm+m]
    mov     %rdx, %r10
    imul    24(%rsp), %r10         # m*nl
    add     %rcx, %r10             # + l
    mov     80(%rsp), %r11         # D pointer
    movsd   (%r11,%r10,8), %xmm2   # D[m*nl+l]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rdx
    jmp     .L2_m
.L2_m_end:
    mov     %rax, %r8
    imul    24(%rsp), %r8          # j*nl
    add     %rcx, %r8              # + l
    mov     64(%rsp), %r9          # F pointer
    movsd   %xmm0, (%r9,%r8,8)
    inc     %rcx
    jmp     .L2_l
.L2_l_end:
    inc     %rax
    jmp     .L2_j
.L2_j_end:

    # ----------------------------------------------------------------
    # Loop 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
    # ----------------------------------------------------------------
    xor     %rax, %rax             # i = 0
.L3_i:
    cmp     0(%rsp), %rax
    jge     .L3_i_end
    xor     %rcx, %rcx             # l = 0
.L3_l:
    cmp     24(%rsp), %rcx
    jge     .L3_l_end
    pxor    %xmm0, %xmm0           # sum = 0
    xor     %rdx, %rdx             # j = 0
.L3_j:
    cmp     8(%rsp), %rdx
    jge     .L3_j_end
    mov     %rax, %r8
    imul    8(%rsp), %r8           # i*nj
    add     %rdx, %r8              # + j
    mov     40(%rsp), %r9          # E pointer
    movsd   (%r9,%r8,8), %xmm1     # E[i*nj+j]
    mov     %rdx, %r10
    imul    24(%rsp), %r10         # j*nl
    add     %rcx, %r10             # + l
    mov     64(%rsp), %r11         # F pointer
    movsd   (%r11,%r10,8), %xmm2   # F[j*nl+l]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rdx
    jmp     .L3_j
.L3_j_end:
    mov     %rax, %r8
    imul    24(%rsp), %r8          # i*nl
    add     %rcx, %r8              # + l
    mov     88(%rsp), %r9          # G pointer
    movsd   %xmm0, (%r9,%r8,8)
    inc     %rcx
    jmp     .L3_l
.L3_l_end:
    inc     %rax
    jmp     .L3_i
.L3_i_end:

    add     $96, %rsp
    ret

    .size mm3, .-mm3
