# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# E = A (ni x nk) * B (nk x nj) -> ni x nj
# F = C (nj x nm) * D (nm x nl) -> nj x nl
# G = E (ni x nj) * F (nj x nl) -> ni x nl

    .text
    .globl mm3
    .type mm3,@function
mm3:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp
    # local storage layout at [rsp..rsp+63]:
    #  0: ni
    #  8: nj
    # 16: nk
    # 24: nl
    # 32: nm
    # 40: E
    # 48: F
    # 56: G

    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movq    %r8,  32(%rsp)     # nm
    movq    %r9,  40(%rsp)     # E

    # incoming stack args, relative to rsp now (after 6 pushes=48 + sub 64 = 112, plus ret addr 8)
    # entry_rsp = rsp_now + 112 + 8  (112 = our pushes/sub, 8 = return address)
    # entry_rsp+8  = A   => rsp_now + 128
    # entry_rsp+16 = B   => rsp_now + 136
    # entry_rsp+24 = F   => rsp_now + 144
    # entry_rsp+32 = C   => rsp_now + 152
    # entry_rsp+40 = D   => rsp_now + 160
    # entry_rsp+48 = G   => rsp_now + 168
    movq    128(%rsp), %rax    # A
    movq    136(%rsp), %rbx    # B
    movq    144(%rsp), %rcx    # F
    movq    %rcx, 48(%rsp)
    movq    152(%rsp), %rcx    # C
    movq    160(%rsp), %rdx    # D
    movq    168(%rsp), %r8     # G
    movq    %r8, 56(%rsp)

    movq    %rax, %r10         # A ptr
    movq    %rbx, %r11         # B ptr
    movq    %rcx, %r12         # C ptr
    movq    %rdx, %r13         # D ptr

    # =========================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> E (ni x nj)
    # =========================================================
    movq    40(%rsp), %r14     # E ptr
    movq    0(%rsp), %rdi      # ni
    movq    16(%rsp), %rdx     # nk
    movq    8(%rsp), %rsi      # nj

    xor     %rbp, %rbp         # i = 0
s1_i_loop:
    cmp     %rdi, %rbp
    jge     s1_done
    xor     %rbx, %rbx         # j = 0
s1_j_loop:
    cmp     %rsi, %rbx
    jge     s1_j_done
    vxorpd  %xmm0, %xmm0, %xmm0  # acc = 0
    xor     %rcx, %rcx           # k = 0
    # E[i*nj+j] = sum_k A[i*nk+k]*B[k*nj+j]
    movq    %rbp, %rax
    imulq   %rdx, %rax           # i*nk
    movq    %rbx, %r8            # j
s1_k_loop:
    cmp     %rdx, %rcx
    jge     s1_k_done
    movq    %rax, %r9
    addq    %rcx, %r9            # i*nk+k
    vmovsd  (%r10,%r9,8), %xmm1  # A[i*nk+k]
    movq    %rcx, %r9
    imulq   %rsi, %r9            # k*nj
    addq    %r8, %r9             # k*nj+j
    vmovsd  (%r11,%r9,8), %xmm2  # B[k*nj+j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     s1_k_loop
s1_k_done:
    movq    %rbp, %r9
    imulq   %rsi, %r9
    addq    %rbx, %r9
    vmovsd  %xmm0, (%r14,%r9,8)
    inc     %rbx
    jmp     s1_j_loop
s1_j_done:
    inc     %rbp
    jmp     s1_i_loop
s1_done:

    # =========================================================
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> F (nj x nl)
    # =========================================================
    movq    48(%rsp), %r14     # F ptr
    movq    8(%rsp), %rdi      # nj
    movq    32(%rsp), %rdx     # nm
    movq    24(%rsp), %rsi     # nl

    xor     %rbp, %rbp         # i = 0 (row of C, 0..nj-1)
s2_i_loop:
    cmp     %rdi, %rbp
    jge     s2_done
    xor     %rbx, %rbx         # j = 0 (col of D, 0..nl-1)
s2_j_loop:
    cmp     %rsi, %rbx
    jge     s2_j_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rcx, %rcx         # k = 0
    movq    %rbp, %rax
    imulq   %rdx, %rax         # i*nm
    movq    %rbx, %r8          # j
s2_k_loop:
    cmp     %rdx, %rcx
    jge     s2_k_done
    movq    %rax, %r9
    addq    %rcx, %r9          # i*nm+k
    vmovsd  (%r12,%r9,8), %xmm1  # C[i*nm+k]
    movq    %rcx, %r9
    imulq   %rsi, %r9          # k*nl
    addq    %r8, %r9           # k*nl+j
    vmovsd  (%r13,%r9,8), %xmm2  # D[k*nl+j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     s2_k_loop
s2_k_done:
    movq    %rbp, %r9
    imulq   %rsi, %r9
    addq    %rbx, %r9
    vmovsd  %xmm0, (%r14,%r9,8)
    inc     %rbx
    jmp     s2_j_loop
s2_j_done:
    inc     %rbp
    jmp     s2_i_loop
s2_done:

    # =========================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> G (ni x nl)
    # =========================================================
    movq    40(%rsp), %r10     # E ptr
    movq    48(%rsp), %r11     # F ptr
    movq    56(%rsp), %r14     # G ptr
    movq    0(%rsp), %rdi      # ni
    movq    8(%rsp), %rdx      # nj
    movq    24(%rsp), %rsi     # nl

    xor     %rbp, %rbp         # i = 0
s3_i_loop:
    cmp     %rdi, %rbp
    jge     s3_done
    xor     %rbx, %rbx         # j (col of G) = 0
s3_j_loop:
    cmp     %rsi, %rbx
    jge     s3_j_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rcx, %rcx         # k = 0
    movq    %rbp, %rax
    imulq   %rdx, %rax         # i*nj
    movq    %rbx, %r8          # j
s3_k_loop:
    cmp     %rdx, %rcx
    jge     s3_k_done
    movq    %rax, %r9
    addq    %rcx, %r9          # i*nj+k
    vmovsd  (%r10,%r9,8), %xmm1  # E[i*nj+k]
    movq    %rcx, %r9
    imulq   %rsi, %r9          # k*nl
    addq    %r8, %r9           # k*nl+j
    vmovsd  (%r11,%r9,8), %xmm2  # F[k*nl+j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     s3_k_loop
s3_k_done:
    movq    %rbp, %r9
    imulq   %rsi, %r9
    addq    %rbx, %r9
    vmovsd  %xmm0, (%r14,%r9,8)
    inc     %rbx
    jmp     s3_j_loop
s3_j_done:
    inc     %rbp
    jmp     s3_i_loop
s3_done:

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
