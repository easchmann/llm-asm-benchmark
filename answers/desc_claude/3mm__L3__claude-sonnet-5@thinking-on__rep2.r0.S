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
#   stack: [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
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
    sub     rsp, 104

    mov     [rsp+0],  rdi      # ni
    mov     [rsp+8],  rsi      # nj
    mov     [rsp+16], rdx      # nk
    mov     [rsp+24], rcx      # nl
    mov     [rsp+32], r8       # nm
    mov     [rsp+40], r9       # E

    mov     rax, [rsp+112]     # A  (old [rsp_entry+8])
    mov     [rsp+48], rax
    mov     rax, [rsp+120]     # B
    mov     [rsp+56], rax
    mov     rax, [rsp+128]     # F
    mov     [rsp+64], rax
    mov     rax, [rsp+136]     # C
    mov     [rsp+72], rax
    mov     rax, [rsp+144]     # D
    mov     [rsp+80], rax
    mov     rax, [rsp+152]     # G
    mov     [rsp+88], rax

    # ---------------- MM1: E = A * B ----------------
    xor     r8, r8             # i = 0
.mm1_i:
    cmp     r8, [rsp+0]        # ni
    jge     .mm1_i_end
    xor     r9, r9             # j = 0
.mm1_j:
    cmp     r9, [rsp+8]        # nj
    jge     .mm1_j_end
    pxor    xmm0, xmm0
    xor     r10, r10           # k = 0
.mm1_k:
    cmp     r10, [rsp+16]      # nk
    jge     .mm1_k_end
    mov     rax, r8
    imul    rax, [rsp+16]      # i*nk
    add     rax, r10
    mov     rdx, [rsp+48]      # A
    movsd   xmm1, [rdx+rax*8]
    mov     rax, r10
    imul    rax, [rsp+8]       # k*nj
    add     rax, r9
    mov     rdx, [rsp+56]      # B
    movsd   xmm2, [rdx+rax*8]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    inc     r10
    jmp     .mm1_k
.mm1_k_end:
    mov     rax, r8
    imul    rax, [rsp+8]       # i*nj
    add     rax, r9
    mov     rdx, [rsp+40]      # E
    movsd   [rdx+rax*8], xmm0
    inc     r9
    jmp     .mm1_j
.mm1_j_end:
    inc     r8
    jmp     .mm1_i
.mm1_i_end:

    # ---------------- MM2: F = C * D ----------------
    xor     r8, r8             # j = 0
.mm2_j:
    cmp     r8, [rsp+8]        # nj
    jge     .mm2_j_end
    xor     r9, r9             # l = 0
.mm2_l:
    cmp     r9, [rsp+24]       # nl
    jge     .mm2_l_end
    pxor    xmm0, xmm0
    xor     r10, r10           # m = 0
.mm2_m:
    cmp     r10, [rsp+32]      # nm
    jge     .mm2_m_end
    mov     rax, r8
    imul    rax, [rsp+32]      # j*nm
    add     rax, r10
    mov     rdx, [rsp+72]      # C
    movsd   xmm1, [rdx+rax*8]
    mov     rax, r10
    imul    rax, [rsp+24]      # m*nl
    add     rax, r9
    mov     rdx, [rsp+80]      # D
    movsd   xmm2, [rdx+rax*8]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    inc     r10
    jmp     .mm2_m
.mm2_m_end:
    mov     rax, r8
    imul    rax, [rsp+24]      # j*nl
    add     rax, r9
    mov     rdx, [rsp+64]      # F
    movsd   [rdx+rax*8], xmm0
    inc     r9
    jmp     .mm2_l
.mm2_l_end:
    inc     r8
    jmp     .mm2_j
.mm2_j_end:

    # ---------------- MM3: G = E * F ----------------
    xor     r8, r8             # i = 0
.mm3_i:
    cmp     r8, [rsp+0]        # ni
    jge     .mm3_i_end
    xor     r9, r9             # l = 0
.mm3_l:
    cmp     r9, [rsp+24]       # nl
    jge     .mm3_l_end
    pxor    xmm0, xmm0
    xor     r10, r10           # j = 0
.mm3_j:
    cmp     r10, [rsp+8]       # nj
    jge     .mm3_j_end
    mov     rax, r8
    imul    rax, [rsp+8]       # i*nj
    add     rax, r10
    mov     rdx, [rsp+40]      # E
    movsd   xmm1, [rdx+rax*8]
    mov     rax, r10
    imul    rax, [rsp+24]      # j*nl
    add     rax, r9
    mov     rdx, [rsp+64]      # F
    movsd   xmm2, [rdx+rax*8]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    inc     r10
    jmp     .mm3_j
.mm3_j_end:
    mov     rax, r8
    imul    rax, [rsp+24]      # i*nl
    add     rax, r9
    mov     rdx, [rsp+88]      # G
    movsd   [rdx+rax*8], xmm0
    inc     r9
    jmp     .mm3_l
.mm3_l_end:
    inc     r8
    jmp     .mm3_i
.mm3_i_end:

    add     rsp, 104
    ret
