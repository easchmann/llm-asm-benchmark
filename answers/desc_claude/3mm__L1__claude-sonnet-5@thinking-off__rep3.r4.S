# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Args (SysV):
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
# r9 = E
# [rsp+8]  = A   (on entry, before any push)
# [rsp+16] = B
# [rsp+24] = F
# [rsp+32] = C
# [rsp+40] = D
# [rsp+48] = G

    .globl mm3
    .text
    .p2align 4
mm3:
    # Read all stack-passed args into caller-saved scratch registers
    # (rax, r10, r11 are caller-saved and not yet used) before pushing
    # any callee-saved registers.
    movq    8(%rsp), %rax     # A
    movq    16(%rsp), %r10    # B
    movq    24(%rsp), %r11    # F

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # After 6 pushes, return address is at original position +48.
    # Stack-passed args (originally at rsp+8.. before any push) are now
    # at rsp+48+8 = rsp+56, etc.
    movq    56(%rsp), %rbx    # not used, placeholder removed below

    sub     $96, %rsp

    # Local frame layout (relative to current rsp):
    #  0: ni   8: nj  16: nk  24: nl  32: nm
    # 40: A    48: B  56: E   64: F   72: C
    # 80: D    88: G
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)

    movq    %rax, 40(%rsp)    # A
    movq    %r10, 48(%rsp)    # B
    movq    %r9,  56(%rsp)    # E
    movq    %r11, 64(%rsp)    # F

    # Now fetch C, D, G from the original stack location.
    # Current rsp = original_rsp - 8(retaddr already accounted) ... compute directly:
    # We pushed 6 regs (48 bytes) then subtracted 96 bytes => total offset from
    # original rsp (at function entry, before return address consideration) is 144.
    # Original arg positions (relative to entry rsp, where retaddr is at 0):
    #   A at 8, B at 16, F at 24, C at 32, D at 40, G at 48
    # Current rsp = entry_rsp - 144
    # So original location X is at current rsp + 144 + X
    movq    144+32(%rsp), %rbx   # C
    movq    144+40(%rsp), %rcx   # D
    movq    144+48(%rsp), %rdx   # G

    movq    %rbx, 72(%rsp)    # C
    movq    %rcx, 80(%rsp)    # D
    movq    %rdx, 88(%rsp)    # G

    # ---- Step 1: E = A * B  (ni x nk) * (nk x nj) = ni x nj ----
    movq    0(%rsp), %r14      # ni
    movq    8(%rsp), %r15      # nj
    movq    16(%rsp), %rbx     # nk
    movq    40(%rsp), %rax     # A
    movq    48(%rsp), %rcx     # B
    movq    56(%rsp), %rdx     # E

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
    movq    8(%rsp), %r14      # nj
    movq    24(%rsp), %r15     # nl
    movq    32(%rsp), %rbx     # nm
    movq    72(%rsp), %rax     # C
    movq    80(%rsp), %rcx     # D
    movq    64(%rsp), %rdx     # F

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
    movq    0(%rsp), %r14      # ni
    movq    24(%rsp), %r15     # nl
    movq    8(%rsp), %rbx      # nj  (inner dim)
    movq    56(%rsp), %rax     # E
    movq    64(%rsp), %rcx     # F
    movq    88(%rsp), %rdx     # G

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
