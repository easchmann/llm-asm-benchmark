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
    push    %r10
    push    %r11
    push    %r8
    push    %r9
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx

    mov     40(%rbp), %r14      # ni
    mov     48(%rbp), %r13      # nj
    mov     56(%rbp), %r12      # nk
    mov     64(%rbp), %r11      # nl
    mov     72(%rbp), %r10      # nm
    mov     80(%rbp), %r9       # E
    mov     88(%rbp), %rbx      # A
    mov     96(%rbp), %r15      # B
    mov     104(%rbp), %rdi     # F
    mov     112(%rbp), %rsi     # C
    mov     120(%rbp), %rdx     # D
    mov     128(%rbp), %r8      # G

    mov     %r10, -8(%rbp)      # save nm
    mov     %rdx, -16(%rbp)     # save D pointer

    # E = A * B
    mov     $0, %rax
.L1_i:
    cmp     %r14, %rax
    jge     .L1_di
    mov     %r12, %rcx
    imul    %rax, %rcx
    shl     $3, %rcx
    lea     (%rbx, %rcx), %rcx
    mov     %rcx, -24(%rbp)
    mov     $0, %rdx
.L1_j:
    cmp     %r13, %rdx
    jge     .L1_dj
    xorpd   %xmm1, %xmm1
    mov     $0, %r10
.L1_k:
    cmp     %r12, %r10
    jge     .L1_dk
    mov     -24(%rbp), %rcx
    lea     (%rcx, %r10, 8), %rcx
    movsd   (%rcx), %xmm0
    mov     %r13, %rcx
    imul    %r10, %rcx
    add     %rdx, %rcx
    shl     $3, %rcx
    lea     (%r15, %rcx), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1
    inc     %r10
    jmp     .L1_k
.L1_dk:
    mov     %r13, %rcx
    imul    %rax, %rcx
    add     %rdx, %rcx
    shl     $3, %rcx
    lea     (%r9, %rcx), %rcx
    movsd   %xmm1, (%rcx)
    inc     %rdx
    jmp     .L1_j
.L1_dj:
    inc     %rax
    jmp     .L1_i
.L1_di:

    # F = C * D
    mov     $0, %rax
.L2_i:
    cmp     %r13, %rax
    jge     .L2_di
    mov     -8(%rbp), %rcx
    imul    %rax, %rcx
    shl     $3, %rcx
    lea     (%rsi, %rcx), %rcx
    mov     %rcx, -24(%rbp)
    mov     $0, %rdx
.L2_j:
    cmp     %r11, %rdx
    jge     .L2_dj
    xorpd   %xmm1, %xmm1
    mov     $0, %r10
.L2_k:
    cmp     -8(%rbp), %r10
    jge     .L2_dk
    mov     -24(%rbp), %rcx
    lea     (%rcx, %r10, 8), %rcx
    movsd   (%rcx), %xmm0
    mov     %r11, %rcx
    imul    %r10, %rcx
    add     %rdx, %rcx
    shl     $3, %rcx
    mov     -16(%rbp), %rcx
    lea     (%rcx, %r10, 8), %rcx  # WRONG: D is column-major in k, need k*nl+j
    # Fix: D[k][j] = D + (k*nl + j)*8
    mov     %r11, %r15
    imul    %r10, %r15
    add     %rdx, %r15
    shl     $3, %r15
    mov     -16(%rbp), %rcx
    lea     (%rcx, %r15), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1
    inc     %r10
    jmp     .L2_k
.L2_dk:
    mov     %r11, %rcx
    imul    %rax, %rcx
    add     %rdx, %rcx
    shl     $3, %rcx
    lea     (%rdi, %rcx), %rcx
    movsd   %xmm1, (%rcx)
    inc     %rdx
    jmp     .L2_j
.L2_dj:
    inc     %rax
    jmp     .L2_i
.L2_di:

    # G = E * F
    mov     $0, %rax
.L3_i:
    cmp     %r14, %rax
    jge     .L3_di
    mov     %r13, %rcx
    imul    %rax, %rcx
    shl     $3, %rcx
    lea     (%r9, %rcx), %rcx
    mov     %rcx, -24(%rbp)
    mov     $0, %rdx
.L3_j:
    cmp     %r11, %rdx
    jge     .L3_dj
    xorpd   %xmm1, %xmm1
    mov     $0, %r10
.L3_k:
    cmp     %r13, %r10
    jge     .L3_dk
    mov     -24(%rbp), %rcx
    lea     (%rcx, %r10, 8), %rcx
    movsd   (%rcx), %xmm0
    mov     %r11, %rcx
    imul    %r10, %rcx
    add     %rdx, %rcx
    shl     $3, %rcx
    lea     (%rdi, %rcx), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm1
    inc     %r10
    jmp     .L3_k
.L3_dk:
    mov     %r11, %rcx
    imul    %rax, %rcx
    add     %rdx, %rcx
    shl     $3, %rcx
    lea     (%r8, %rcx), %rcx
    movsd   %xmm1, (%rcx)
    inc     %rdx
    jmp     .L3_j
.L3_dj:
    inc     %rax
    jmp     .L3_i
.L3_di:
    add     $120, %rsp
    pop     %rbp
    ret
.size mm3, .-mm3
