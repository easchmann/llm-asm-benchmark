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

    // rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    // r9=E, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F
    // 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G

    // Step 1: E = A * B  (ni x nj)
    mov     %rdi, %r10              // i = 0
.L_ni_E:
    mov     %rsi, %r11              // j = 0
.L_nj_E:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14d, %r14d            // k = 0

    // base address for A[i,0]
    mov     %r10, %rax
    imul    %rdx, %rax
    shl     $3, %rax
    add     16(%rbp), %rax          // A + i*nk*8

    // base address for B[0,j]
    mov     %r11, %rbx
    shl     $3, %rbx
    add     24(%rbp), %rbx          // B + j*8

.L_k_E:
    vmovsd  (%rax,%r14,8), %xmm1    // A[i,k]
    // B[k,j] = B + (k*nj + j)*8  ; we'll update pointer
    vmovsd  (%rbx), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    add     %rsi, %rbx              // next row in B: +nj*8
    inc     %r14
    cmp     %rdx, %r14
    jl      .L_k_E

    // store E[i,j]
    mov     %r10, %rax
    imul    %rsi, %rax
    add     %r11, %rax
    shl     $3, %rax
    add     %r9, %rax
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rsi, %r11
    jl      .L_nj_E

    inc     %r10
    cmp     %rdi, %r10
    jl      .L_ni_E

    // Step 2: F = C * D  (nj x nl)
    mov     %rsi, %r10              // i = 0 (row in C)
.L_ni_F:
    mov     %rcx, %r11              // j = 0 (col in D)
.L_nj_F:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14d, %r14d            // k = 0

    // C[i,0] base
    mov     %r10, %rax
    imul    %r8, %rax
    shl     $3, %rax
    add     40(%rbp), %rax          // C + i*nm*8

    // D[0,j] base
    mov     %r11, %rbx
    shl     $3, %rbx
    add     48(%rbp), %rbx          // D + j*8

.L_k_F:
    vmovsd  (%rax,%r14,8), %xmm1    // C[i,k]
    vmovsd  (%rbx), %xmm2           // D[k,j]
    vfmadd231sd %xmm1, %xmm2, %xmm0

    add     %rcx, %rbx              // next row of D: +nl*8
    inc     %r14
    cmp     %r8, %r14
    jl      .L_k_F

    // store F[i,j]  (F at 32(%rbp))
    mov     %r10, %rax
    imul    %rcx, %rax
    add     %r11, %rax
    shl     $3, %rax
    add     32(%rbp), %rax
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rcx, %r11
    jl      .L_nj_F

    inc     %r10
    cmp     %rsi, %r10
    jl      .L_ni_F

    // Step 3: G = E * F  (ni x nl)
    mov     %rdi, %r10              // i = 0
.L_ni_G:
    mov     %rcx, %r11              // j = 0
.L_nj_G:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14d, %r14d            // k = 0

    // E[i,0] base
    mov     %r10, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    add     %r9, %rax

    // F[0,j] base
    mov     %r11, %rbx
    shl     $3, %rbx
    add     32(%rbp), %rbx          // F + j*8

.L_k_G:
    vmovsd  (%rax,%r14,8), %xmm1    // E[i,k]
    vmovsd  (%rbx), %xmm2           // F[k,j]
    vfmadd231sd %xmm1, %xmm2, %xmm0

    add     %rcx, %rbx              // next row in F: +nl*8
    inc     %r14
    cmp     %rsi, %r14
    jl      .L_k_G

    // store G[i,j]  (G at 56(%rbp))
    mov     %r10, %rax
    imul    %rcx, %rax
    add     %r11, %rax
    shl     $3, %rax
    add     56(%rbp), %rax
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rcx, %r11
    jl      .L_nj_G

    inc     %r10
    cmp     %rdi, %r10
    jl      .L_ni_G

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
