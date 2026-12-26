# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G);
#
# Computes E = A*B (ni x nk times nk x nj -> ni x nj)
#          F = C*D (nj x nm times nm x nl -> nj x nl)
#          G = E*F (ni x nj times nj x nl -> ni x nl)
#
# SysV AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack (at entry): [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
#
# Local frame (after "sub rsp,104"), offsets from rsp:
#   0  : ni
#   8  : nj
#   16 : nk
#   24 : nl
#   32 : nm
#   40 : E
#   48 : A
#   56 : B
#   64 : F
#   72 : C
#   80 : D
#   88 : G

.globl mm3
.text
mm3:
    sub     $104, %rsp

    mov     %rdi, 0(%rsp)      # ni
    mov     %rsi, 8(%rsp)      # nj
    mov     %rdx, 16(%rsp)     # nk
    mov     %rcx, 24(%rsp)     # nl
    mov     %r8,  32(%rsp)     # nm
    mov     %r9,  40(%rsp)     # E

    mov     112(%rsp), %rax    # A  (112 = 104 + 8)
    mov     %rax, 48(%rsp)
    mov     120(%rsp), %rax    # B
    mov     %rax, 56(%rsp)
    mov     128(%rsp), %rax    # F
    mov     %rax, 64(%rsp)
    mov     136(%rsp), %rax    # C
    mov     %rax, 72(%rsp)
    mov     144(%rsp), %rax    # D
    mov     %rax, 80(%rsp)
    mov     152(%rsp), %rax    # G
    mov     %rax, 88(%rsp)

    # ---------------- MM1: E = A * B ----------------
    xor     %r8, %r8           # i = 0
.mm1_i:
    cmp     0(%rsp), %r8       # ni
    jge     .mm1_i_end
    xor     %r9, %r9           # j = 0
.mm1_j:
    cmp     8(%rsp), %r9       # nj
    jge     .mm1_j_end
    pxor    %xmm0, %xmm0
    xor     %r10, %r10         # k = 0
.mm1_k:
    cmp     16(%rsp), %r10     # nk
    jge     .mm1_k_end
    mov     %r8, %rax
    imul    16(%rsp), %rax     # i*nk
    add     %r10, %rax
    mov     48(%rsp), %rdx     # A
    movsd   (%rdx,%rax,8), %xmm1
    mov     %r10, %rax
    imul    8(%rsp), %rax      # k*nj
    add     %r9, %rax
    mov     56(%rsp), %rdx     # B
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .mm1_k
.mm1_k_end:
    mov     %r8, %rax
    imul    8(%rsp), %rax      # i*nj
    add     %r9, %rax
    mov     40(%rsp), %rdx     # E
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %r9
    jmp     .mm1_j
.mm1_j_end:
    inc     %r8
    jmp     .mm1_i
.mm1_i_end:

    # ---------------- MM2: F = C * D ----------------
    xor     %r8, %r8           # j = 0
.mm2_j:
    cmp     8(%rsp), %r8       # nj
    jge     .mm2_j_end
    xor     %r9, %r9           # l = 0
.mm2_l:
    cmp     24(%rsp), %r9      # nl
    jge     .mm2_l_end
    pxor    %xmm0, %xmm0
    xor     %r10, %r10         # m = 0
.mm2_m:
    cmp     32(%rsp), %r10     # nm
    jge     .mm2_m_end
    mov     %r8, %rax
    imul    32(%rsp), %rax     # j*nm
    add     %r10, %rax
    mov     72(%rsp), %rdx     # C
    movsd   (%rdx,%rax,8), %xmm1
    mov     %r10, %rax
    imul    24(%rsp), %rax     # m*nl
    add     %r9, %rax
    mov     80(%rsp), %rdx     # D
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .mm2_m
.mm2_m_end:
    mov     %r8, %rax
    imul    24(%rsp), %rax     # j*nl
    add     %r9, %rax
    mov     64(%rsp), %rdx     # F
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %r9
    jmp     .mm2_l
.mm2_l_end:
    inc     %r8
    jmp     .mm2_j
.mm2_j_end:

    # ---------------- MM3: G = E * F ----------------
    xor     %r8, %r8           # i = 0
.mm3_i:
    cmp     0(%rsp), %r8       # ni
    jge     .mm3_i_end
    xor     %r9, %r9           # l = 0
.mm3_l:
    cmp     24(%rsp), %r9      # nl
    jge     .mm3_l_end
    pxor    %xmm0, %xmm0
    xor     %r10, %r10         # j = 0
.mm3_j:
    cmp     8(%rsp), %r10      # nj
    jge     .mm3_j_end
    mov     %r8, %rax
    imul    8(%rsp), %rax      # i*nj
    add     %r10, %rax
    mov     40(%rsp), %rdx     # E
    movsd   (%rdx,%rax,8), %xmm1
    mov     %r10, %rax
    imul    24(%rsp), %rax     # j*nl
    add     %r9, %rax
    mov     64(%rsp), %rdx     # F
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .mm3_j
.mm3_j_end:
    mov     %r8, %rax
    imul    24(%rsp), %rax     # i*nl
    add     %r9, %rax
    mov     88(%rsp), %rdx     # G
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %r9
    jmp     .mm3_l
.mm3_l_end:
    inc     %r8
    jmp     .mm3_i
.mm3_i_end:

    add     $104, %rsp
    ret
