# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D) as three separate matrix products:
#   E = A B   (ni x nj)
#   F = C D   (nj x nl)
#   G = E F   (ni x nl)
#
# Row-wise broadcast/outer-product formulation, AVX (4 doubles/vector)
# with scalar VEX tails.  No calls, no AVX-512, no FMA.
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack after frame: A = 16(%rbp), B = 24(%rbp), F = 32(%rbp),
#                      C = 40(%rbp), D = 48(%rbp), G = 56(%rbp)
#
# Register use:
#   r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm, r9 = E base
#   rax = destination row length rounded down to multiple of 4
#   rcx = destination column index
#   rdx = current reduction-source row pointer
#   rsi = current coefficient-source row pointer
#   rdi = current destination row pointer
#   r10 = outer (destination row) index, r11 = reduction index
#   ymm0 = zero / broadcast coefficient, ymm1 = source row values,
#   ymm2 = destination accumulate

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = ni
    mov     %rsi, %r13              # r13 = nj
    mov     %rdx, %r14              # r14 = nk
    mov     %rcx, %r15              # r15 = nl
    mov     %r8,  %rbx              # rbx = nm
                                    # r9  = E base (kept)

#======================================================================
# Pass 1: E = A * B    (A: ni x nk, B: nk x nj, E: ni x nj)
#======================================================================
    mov     16(%rbp), %rsi          # rsi = current A row
    mov     %r9, %rdi               # rdi = current E row
    mov     %r13, %rax
    and     $-4, %rax               # rax = nj & ~3
    xor     %r10d, %r10d            # i = 0
.Le_i:
    cmp     %r12, %r10
    jge     .Le_i_done

    # ---- zero E row i ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx              # j = 0
.Le_zv:
    cmp     %rax, %rcx
    jge     .Le_zv_done
    vmovupd %ymm0, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Le_zv
.Le_zv_done:
.Le_zt:
    cmp     %r13, %rcx
    jge     .Le_zt_done
    vmovsd  %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Le_zt
.Le_zt_done:

    # ---- accumulate over k ----
    mov     24(%rbp), %rdx          # rdx = current B row (k = 0)
    xor     %r11d, %r11d            # k = 0
.Le_k:
    cmp     %r14, %r11
    jge     .Le_k_done
    vbroadcastsd (%rsi,%r11,8), %ymm0   # ymm0 = A(i,k)
    xor     %ecx, %ecx              # j = 0
.Le_v:
    cmp     %rax, %rcx
    jge     .Le_v_done
    vmovupd (%rdx,%rcx,8), %ymm1        # B(k, j..j+3)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%rcx,8), %ymm2        # E(i, j..j+3)
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Le_v
.Le_v_done:
.Le_t:
    cmp     %r13, %rcx
    jge     .Le_t_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Le_t
.Le_t_done:
    lea     (%rdx,%r13,8), %rdx         # B row k+1 (stride nj)
    inc     %r11
    jmp     .Le_k
.Le_k_done:
    lea     (%rsi,%r14,8), %rsi         # A row i+1 (stride nk)
    lea     (%rdi,%r13,8), %rdi         # E row i+1 (stride nj)
    inc     %r10
    jmp     .Le_i
.Le_i_done:

#======================================================================
# Pass 2: F = C * D    (C: nj x nm, D: nm x nl, F: nj x nl)
#======================================================================
    mov     40(%rbp), %rsi          # rsi = current C row
    mov     32(%rbp), %rdi          # rdi = current F row
    mov     %r15, %rax
    and     $-4, %rax               # rax = nl & ~3
    xor     %r10d, %r10d            # j = 0
.Lf_j:
    cmp     %r13, %r10
    jge     .Lf_j_done

    # ---- zero F row j ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx              # l = 0
.Lf_zv:
    cmp     %rax, %rcx
    jge     .Lf_zv_done
    vmovupd %ymm0, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Lf_zv
.Lf_zv_done:
.Lf_zt:
    cmp     %r15, %rcx
    jge     .Lf_zt_done
    vmovsd  %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lf_zt
.Lf_zt_done:

    # ---- accumulate over m ----
    mov     48(%rbp), %rdx          # rdx = current D row (m = 0)
    xor     %r11d, %r11d            # m = 0
.Lf_m:
    cmp     %rbx, %r11
    jge     .Lf_m_done
    vbroadcastsd (%rsi,%r11,8), %ymm0   # ymm0 = C(j,m)
    xor     %ecx, %ecx              # l = 0
.Lf_v:
    cmp     %rax, %rcx
    jge     .Lf_v_done
    vmovupd (%rdx,%rcx,8), %ymm1        # D(m, l..l+3)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%rcx,8), %ymm2        # F(j, l..l+3)
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Lf_v
.Lf_v_done:
.Lf_t:
    cmp     %r15, %rcx
    jge     .Lf_t_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lf_t
.Lf_t_done:
    lea     (%rdx,%r15,8), %rdx         # D row m+1 (stride nl)
    inc     %r11
    jmp     .Lf_m
.Lf_m_done:
    lea     (%rsi,%rbx,8), %rsi         # C row j+1 (stride nm)
    lea     (%rdi,%r15,8), %rdi         # F row j+1 (stride nl)
    inc     %r10
    jmp     .Lf_j
.Lf_j_done:

#======================================================================
# Pass 3: G = E * F    (E: ni x nj, F: nj x nl, G: ni x nl)
#======================================================================
    mov     %r9, %rsi               # rsi = current E row
    mov     56(%rbp), %rdi          # rdi = current G row
    mov     %r15, %rax
    and     $-4, %rax               # rax = nl & ~3
    xor     %r10d, %r10d            # i = 0
.Lg_i:
    cmp     %r12, %r10
    jge     .Lg_i_done

    # ---- zero G row i ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx              # l = 0
.Lg_zv:
    cmp     %rax, %rcx
    jge     .Lg_zv_done
    vmovupd %ymm0, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Lg_zv
.Lg_zv_done:
.Lg_zt:
    cmp     %r15, %rcx
    jge     .Lg_zt_done
    vmovsd  %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lg_zt
.Lg_zt_done:

    # ---- accumulate over j ----
    mov     32(%rbp), %rdx          # rdx = current F row (j = 0)
    xor     %r11d, %r11d            # j = 0
.Lg_j:
    cmp     %r13, %r11
    jge     .Lg_j_done
    vbroadcastsd (%rsi,%r11,8), %ymm0   # ymm0 = E(i,j)
    xor     %ecx, %ecx              # l = 0
.Lg_v:
    cmp     %rax, %rcx
    jge     .Lg_v_done
    vmovupd (%rdx,%rcx,8), %ymm1        # F(j, l..l+3)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%rcx,8), %ymm2        # G(i, l..l+3)
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Lg_v
.Lg_v_done:
.Lg_t:
    cmp     %r15, %rcx
    jge     .Lg_t_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lg_t
.Lg_t_done:
    lea     (%rdx,%r15,8), %rdx         # F row j+1 (stride nl)
    inc     %r11
    jmp     .Lg_j
.Lg_j_done:
    lea     (%rsi,%r13,8), %rsi         # E row i+1 (stride nj)
    lea     (%rdi,%r15,8), %rdi         # G row i+1 (stride nl)
    inc     %r10
    jmp     .Lg_i
.Lg_i_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
