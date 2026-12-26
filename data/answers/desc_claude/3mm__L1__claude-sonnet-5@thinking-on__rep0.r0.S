    .text
    .globl mm3
    .type mm3, @function
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp

    # ---- save scalar/register arguments into local frame ----
    mov     %rdi, -48(%rbp)     # ni
    mov     %rsi, -56(%rbp)     # nj
    mov     %rdx, -64(%rbp)     # nk
    mov     %rcx, -72(%rbp)     # nl
    mov     %r8,  -80(%rbp)     # nm
    mov     %r9,  -120(%rbp)    # E

    mov     16(%rbp), %rax      # A (7th arg, on stack)
    mov     %rax, -88(%rbp)
    mov     24(%rbp), %rax      # B
    mov     %rax, -96(%rbp)
    mov     32(%rbp), %rax      # F
    mov     %rax, -128(%rbp)
    mov     40(%rbp), %rax      # C
    mov     %rax, -104(%rbp)
    mov     48(%rbp), %rax      # D
    mov     %rax, -112(%rbp)
    mov     56(%rbp), %rax      # G
    mov     %rax, -136(%rbp)

    # ================= Phase 1: E = A * B  (R=ni, K=nk, C=nj) =================
    mov     -48(%rbp), %r9      # R
    mov     -64(%rbp), %r10     # K
    mov     -56(%rbp), %r11     # C
    mov     -88(%rbp), %rbx     # X = A
    mov     -96(%rbp), %r12     # Y = B
    mov     -120(%rbp), %r13    # Z = E

    xor     %r14, %r14
.L1_i:
    cmp     %r9, %r14
    jge     .L1_i_end
    xor     %r15, %r15
.L1_j:
    cmp     %r11, %r15
    jge     .L1_j_end
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.L1_k:
    cmp     %r10, %rax
    jge     .L1_k_end
    mov     %r14, %rdx
    imul    %r10, %rdx
    add     %rax, %rdx
    movsd   (%rbx,%rdx,8), %xmm1
    mov     %rax, %rcx
    imul    %r11, %rcx
    add     %r15, %rcx
    movsd   (%r12,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .L1_k
.L1_k_end:
    mov     %r14, %rdx
    imul    %r11, %rdx
    add     %r15, %rdx
    movsd   %xmm0, (%r13,%rdx,8)
    inc     %r15
    jmp     .L1_j
.L1_j_end:
    inc     %r14
    jmp     .L1_i
.L1_i_end:

    # ================= Phase 2: F = C * D  (R=nj, K=nm, C=nl) =================
    mov     -56(%rbp), %r9      # R
    mov     -80(%rbp), %r10     # K
    mov     -72(%rbp), %r11     # C
    mov     -104(%rbp), %rbx    # X = C
    mov     -112(%rbp), %r12    # Y = D
    mov     -128(%rbp), %r13    # Z = F

    xor     %r14, %r14
.L2_i:
    cmp     %r9, %r14
    jge     .L2_i_end
    xor     %r15, %r15
.L2_j:
    cmp     %r11, %r15
    jge     .L2_j_end
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.L2_k:
    cmp     %r10, %rax
    jge     .L2_k_end
    mov     %r14, %rdx
    imul    %r10, %rdx
    add     %rax, %rdx
    movsd   (%rbx,%rdx,8), %xmm1
    mov     %rax, %rcx
    imul    %r11, %rcx
    add     %r15, %rcx
    movsd   (%r12,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .L2_k
.L2_k_end:
    mov     %r14, %rdx
    imul    %r11, %rdx
    add     %r15, %rdx
    movsd   %xmm0, (%r13,%rdx,8)
    inc     %r15
    jmp     .L2_j
.L2_j_end:
    inc     %r14
    jmp     .L2_i
.L2_i_end:

    # ================= Phase 3: G = E * F  (R=ni, K=nj, C=nl) =================
    mov     -48(%rbp), %r9      # R
    mov     -56(%rbp), %r10     # K
    mov     -72(%rbp), %r11     # C
    mov     -120(%rbp), %rbx    # X = E
    mov     -128(%rbp), %r12    # Y = F
    mov     -136(%rbp), %r13    # Z = G

    xor     %r14, %r14
.L3_i:
    cmp     %r9, %r14
    jge     .L3_i_end
    xor     %r15, %r15
.L3_j:
    cmp     %r11, %r15
    jge     .L3_j_end
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.L3_k:
    cmp     %r10, %rax
    jge     .L3_k_end
    mov     %r14, %rdx
    imul    %r10, %rdx
    add     %rax, %rdx
    movsd   (%rbx,%rdx,8), %xmm1
    mov     %rax, %rcx
    imul    %r11, %rcx
    add     %r15, %rcx
    movsd   (%r12,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .L3_k
.L3_k_end:
    mov     %r14, %rdx
    imul    %r11, %rdx
    add     %r15, %rdx
    movsd   %xmm0, (%r13,%rdx,8)
    inc     %r15
    jmp     .L3_j
.L3_j_end:
    inc     %r14
    jmp     .L3_i
.L3_i_end:

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
