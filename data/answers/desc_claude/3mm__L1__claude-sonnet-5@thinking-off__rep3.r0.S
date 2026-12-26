# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Args (SysV):
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
# r9 = E
# [rsp+8]  = A
# [rsp+16] = B
# [rsp+24] = F
# [rsp+32] = C
# [rsp+40] = D
# [rsp+48] = G

    .globl mm3
    .text
    .p2align 4
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # stack layout after pushes: return addr at [rsp+56] originally,
    # now with 6 pushes (48 bytes) + return addr, args start at rsp+56+8=... compute properly
    # Before pushes: [rsp+0]=ret, [rsp+8]=A,[rsp+16]=B,[rsp+24]=F,[rsp+32]=C,[rsp+40]=D,[rsp+48]=G
    # After 6 pushes (48 bytes): add 48 to all offsets
    movq    104(%rsp), %rax    # A
    movq    112(%rsp), %rbx    # B
    movq    120(%rsp), %r10    # F
    movq    128(%rsp), %r11    # C
    movq    136(%rsp), %r12    # D
    movq    144(%rsp), %r13    # G

    # Save sizes into registers that survive
    movq    %rdi, %r14         # ni
    movq    %rsi, %r15         # nj
    # nk in rdx, nl in rcx, nm in r8
    # We'll need many sizes; keep on stack area via sub rsp and store.

    sub     $64, %rsp
    movq    %r14, 0(%rsp)      # ni
    movq    %r15, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movq    %r8,  32(%rsp)     # nm
    movq    %rax, 40(%rsp)     # A
    movq    %rbx, 48(%rsp)     # B
    movq    %r9,  56(%rsp)     # E  (r9 originally held E)

    # Now also need F, C, D, G saved somewhere; use another chunk
    sub     $32, %rsp
    movq    %r10, 0(%rsp)      # F
    movq    %r11, 8(%rsp)      # C
    movq    %r12, 16(%rsp)     # D
    movq    %r13, 24(%rsp)     # G

    # ---- Step 1: E = A * B  (ni x nk) * (nk x nj) = ni x nj ----
    movq    0+32(%rsp), %r14      # ni   (offset +32 due to second sub)
    movq    8+32(%rsp), %r15      # nj
    movq    16+32(%rsp), %rbx     # nk
    movq    40+32(%rsp), %rax     # A
    movq    48+32(%rsp), %rcx     # B
    movq    56+32(%rsp), %rdx     # E

    xor     %r8, %r8              # i = 0
.e_i_loop:
    cmp     %r14, %r8
    jge     .e_i_done
    xor     %r9, %r9              # j = 0
.e_j_loop:
    cmp     %r15, %r9
    jge     .e_j_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r10, %r10            # k = 0
.e_k_loop:
    cmp     %rbx, %r10
    jge     .e_k_done
    # A[i*nk + k]
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    vmovsd  (%rax,%r11,8), %xmm1
    # B[k*nj + j]
    movq    %r10, %r12
    imulq   %r15, %r12
    addq    %r9, %r12
    vmovsd  (%rcx,%r12,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r10
    jmp     .e_k_loop
.e_k_done:
    # E[i*nj + j]
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%rdx,%r11,8)
    inc     %r9
    jmp     .e_j_loop
.e_j_done:
    inc     %r8
    jmp     .e_i_loop
.e_i_done:

    # ---- Step 2: F = C * D  (nj x nm) * (nm x nl) = nj x nl ----
    movq    8+32(%rsp), %r14      # nj
    movq    24+32(%rsp), %r15     # nl
    movq    32+32(%rsp), %rbx     # nm
    movq    8+0(%rsp), %rax       # C   (0(%rsp)=F,8=C,16=D,24=G)
    movq    16+0(%rsp), %rcx      # D
    movq    0+0(%rsp), %rdx       # F

    xor     %r8, %r8              # i = 0
.f_i_loop:
    cmp     %r14, %r8
    jge     .f_i_done
    xor     %r9, %r9              # j = 0
.f_j_loop:
    cmp     %r15, %r9
    jge     .f_j_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r10, %r10            # k = 0
.f_k_loop:
    cmp     %rbx, %r10
    jge     .f_k_done
    # C[i*nm + k]
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    vmovsd  (%rax,%r11,8), %xmm1
    # D[k*nl + j]
    movq    %r10, %r12
    imulq   %r15, %r12
    addq    %r9, %r12
    vmovsd  (%rcx,%r12,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r10
    jmp     .f_k_loop
.f_k_done:
    # F[i*nl + j]
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%rdx,%r11,8)
    inc     %r9
    jmp     .f_j_loop
.f_j_done:
    inc     %r8
    jmp     .f_i_loop
.f_i_done:

    # ---- Step 3: G = E * F  (ni x nj) * (nj x nl) = ni x nl ----
    movq    0+32(%rsp), %r14      # ni
    movq    24+32(%rsp), %r15     # nl
    movq    8+32(%rsp), %rbx      # nj  (inner dim)
    movq    56+32(%rsp), %rax     # E
    movq    0+0(%rsp), %rcx       # F
    movq    24+0(%rsp), %rdx      # G

    xor     %r8, %r8              # i = 0
.g_i_loop:
    cmp     %r14, %r8
    jge     .g_i_done
    xor     %r9, %r9              # j = 0
.g_j_loop:
    cmp     %r15, %r9
    jge     .g_j_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r10, %r10            # k = 0
.g_k_loop:
    cmp     %rbx, %r10
    jge     .g_k_done
    # E[i*nj + k]
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    vmovsd  (%rax,%r11,8), %xmm1
    # F[k*nl + j]
    movq    %r10, %r12
    imulq   %r15, %r12
    addq    %r9, %r12
    vmovsd  (%rcx,%r12,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r10
    jmp     .g_k_loop
.g_k_done:
    # G[i*nl + j]
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%rdx,%r11,8)
    inc     %r9
    jmp     .g_j_loop
.g_j_done:
    inc     %r8
    jmp     .g_i_loop
.g_i_done:

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
