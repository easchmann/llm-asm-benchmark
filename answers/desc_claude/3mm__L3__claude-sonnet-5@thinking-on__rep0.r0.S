    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes:
#   E = A * B   (ni x nk) * (nk x nj) = ni x nj
#   F = C * D   (nj x nm) * (nm x nl) = nj x nl
#   G = E * F   (ni x nj) * (nj x nl) = ni x nl
#
# Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args (relative to rbp after "push %rbp; mov %rsp,%rbp"):
#   16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G

mm3:
    push    %rbp
    mov     %rsp, %rbp
    sub     $48, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8,  -40(%rbp)    # nm
    movq    %r9,  -48(%rbp)    # E pointer

    # ---------------- E = A * B ----------------
    mov     -8(%rbp), %r12     # R = ni
    mov     -24(%rbp), %r13    # K = nk
    mov     -16(%rbp), %r14    # C = nj
    mov     16(%rbp), %rsi     # A
    mov     24(%rbp), %rdx     # B
    mov     -48(%rbp), %rcx    # Out = E

    xor     %rax, %rax
.Lm1_i:
    cmp     %r12, %rax
    jge     .Lm1_i_end
    xor     %rdi, %rdi
.Lm1_j:
    cmp     %r14, %rdi
    jge     .Lm1_j_end
    xorpd   %xmm0, %xmm0
    xor     %r11, %r11
    mov     %rax, %r9
    imul    %r13, %r9          # r9 = i*K
    mov     %rax, %r10
    imul    %r14, %r10
    add     %rdi, %r10         # r10 = i*C + j
.Lm1_k:
    cmp     %r13, %r11
    jge     .Lm1_k_end
    mov     %r9, %r8
    add     %r11, %r8          # A index = i*K + k
    movsd   (%rsi,%r8,8), %xmm1
    mov     %r11, %r8
    imul    %r14, %r8
    add     %rdi, %r8          # B index = k*C + j
    movsd   (%rdx,%r8,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    jmp     .Lm1_k
.Lm1_k_end:
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %rdi
    jmp     .Lm1_j
.Lm1_j_end:
    inc     %rax
    jmp     .Lm1_i
.Lm1_i_end:

    # ---------------- F = C * D ----------------
    mov     -16(%rbp), %r12    # R = nj
    mov     -40(%rbp), %r13    # K = nm
    mov     -32(%rbp), %r14    # C = nl
    mov     40(%rbp), %rsi     # C matrix
    mov     48(%rbp), %rdx     # D matrix
    mov     32(%rbp), %rcx     # Out = F

    xor     %rax, %rax
.Lm2_i:
    cmp     %r12, %rax
    jge     .Lm2_i_end
    xor     %rdi, %rdi
.Lm2_j:
    cmp     %r14, %rdi
    jge     .Lm2_j_end
    xorpd   %xmm0, %xmm0
    xor     %r11, %r11
    mov     %rax, %r9
    imul    %r13, %r9
    mov     %rax, %r10
    imul    %r14, %r10
    add     %rdi, %r10
.Lm2_k:
    cmp     %r13, %r11
    jge     .Lm2_k_end
    mov     %r9, %r8
    add     %r11, %r8
    movsd   (%rsi,%r8,8), %xmm1
    mov     %r11, %r8
    imul    %r14, %r8
    add     %rdi, %r8
    movsd   (%rdx,%r8,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    jmp     .Lm2_k
.Lm2_k_end:
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %rdi
    jmp     .Lm2_j
.Lm2_j_end:
    inc     %rax
    jmp     .Lm2_i
.Lm2_i_end:

    # ---------------- G = E * F ----------------
    mov     -8(%rbp), %r12     # R = ni
    mov     -16(%rbp), %r13    # K = nj
    mov     -32(%rbp), %r14    # C = nl
    mov     -48(%rbp), %rsi    # E
    mov     32(%rbp), %rdx     # F
    mov     56(%rbp), %rcx     # Out = G

    xor     %rax, %rax
.Lm3_i:
    cmp     %r12, %rax
    jge     .Lm3_i_end
    xor     %rdi, %rdi
.Lm3_j:
    cmp     %r14, %rdi
    jge     .Lm3_j_end
    xorpd   %xmm0, %xmm0
    xor     %r11, %r11
    mov     %rax, %r9
    imul    %r13, %r9
    mov     %rax, %r10
    imul    %r14, %r10
    add     %rdi, %r10
.Lm3_k:
    cmp     %r13, %r11
    jge     .Lm3_k_end
    mov     %r9, %r8
    add     %r11, %r8
    movsd   (%rsi,%r8,8), %xmm1
    mov     %r11, %r8
    imul    %r14, %r8
    add     %rdi, %r8
    movsd   (%rdx,%r8,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r11
    jmp     .Lm3_k
.Lm3_k_end:
    movsd   %xmm0, (%rcx,%r10,8)
    inc     %rdi
    jmp     .Lm3_j
.Lm3_j_end:
    inc     %rax
    jmp     .Lm3_i
.Lm3_i_end:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $48, %rsp
    pop     %rbp
    ret

    .size mm3, .-mm3
