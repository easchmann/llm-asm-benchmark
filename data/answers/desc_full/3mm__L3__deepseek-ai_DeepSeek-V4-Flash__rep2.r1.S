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
    sub     $8, %rsp

    // Arguments:
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    // stack: A(16), B(24), F(32), C(40), D(48), G(56)

    mov     %rdi, %r13          // ni
    mov     %rsi, %r14          // nj
    mov     %rdx, %r15          // nk
    mov     %rcx, %r12          // nl
    mov     %r8, %rbx           // nm

    // Load pointers
    mov     16(%rbp), %rax      // A
    mov     %rax, -8(%rbp)
    mov     24(%rbp), %rax      // B
    mov     %rax, -16(%rbp)
    mov     32(%rbp), %rax      // F
    mov     %rax, -24(%rbp)
    mov     40(%rbp), %rax      // C
    mov     %rax, -32(%rbp)
    mov     48(%rbp), %rax      // D
    mov     %rax, -40(%rbp)
    mov     56(%rbp), %rax      // G
    mov     %rax, -48(%rbp)

    // Step 1: Compute E = A * B (E is ni x nj)
    xor     %r10, %r10          // i = 0
.Lloop_i1:
    xor     %r11, %r11          // j = 0
.Lloop_j1:
    xorpd   %xmm0, %xmm0        // sum = 0
    xor     %r8, %r8            // k = 0
.Lloop_k1:
    // A[i][k] at address A + (i*nk + k)*8
    mov     -8(%rbp), %rax
    mov     %r10, %rcx
    imul    %r15, %rcx          // i*nk
    add     %r8, %rcx
    movsd   (%rax,%rcx,8), %xmm1

    // B[k][j] at address B + (k*nj + j)*8
    mov     -16(%rbp), %rax
    mov     %r8, %rcx
    imul    %r14, %rcx          // k*nj
    add     %r11, %rcx
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %r15, %r8
    jl      .Lloop_k1

    // Store E[i][j]
    mov     %r9, %rax
    mov     %r10, %rcx
    imul    %r14, %rcx          // i*nj
    add     %r11, %rcx
    movsd   %xmm0, (%rax,%rcx,8)

    inc     %r11
    cmp     %r14, %r11
    jl      .Lloop_j1
    inc     %r10
    cmp     %r13, %r10
    jl      .Lloop_i1

    // Step 2: Compute F = C * D (F is nj x nl)
    xor     %r10, %r10          // i = 0
.Lloop_i2:
    xor     %r11, %r11          // j = 0
.Lloop_j2:
    xorpd   %xmm0, %xmm0        // sum = 0
    xor     %r8, %r8            // k = 0
.Lloop_k2:
    // C[i][k] at address C + (i*nm + k)*8
    mov     -32(%rbp), %rax
    mov     %r10, %rcx
    imul    %rbx, %rcx          // i*nm
    add     %r8, %rcx
    movsd   (%rax,%rcx,8), %xmm1

    // D[k][j] at address D + (k*nl + j)*8
    mov     -40(%rbp), %rax
    mov     %r8, %rcx
    imul    %r12, %rcx          // k*nl
    add     %r11, %rcx
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %rbx, %r8
    jl      .Lloop_k2

    // Store F[i][j]
    mov     -24(%rbp), %rax
    mov     %r10, %rcx
    imul    %r12, %rcx          // i*nl
    add     %r11, %rcx
    movsd   %xmm0, (%rax,%rcx,8)

    inc     %r11
    cmp     %r12, %r11
    jl      .Lloop_j2
    inc     %r10
    cmp     %r14, %r10
    jl      .Lloop_i2

    // Step 3: Compute G = E * F (G is ni x nl)
    xor     %r10, %r10          // i = 0
.Lloop_i3:
    xor     %r11, %r11          // j = 0
.Lloop_j3:
    xorpd   %xmm0, %xmm0        // sum = 0
    xor     %r8, %r8            // k = 0
.Lloop_k3:
    // E[i][k] at address E + (i*nj + k)*8
    mov     %r9, %rax
    mov     %r10, %rcx
    imul    %r14, %rcx          // i*nj
    add     %r8, %rcx
    movsd   (%rax,%rcx,8), %xmm1

    // F[k][j] at address F + (k*nl + j)*8
    mov     -24(%rbp), %rax
    mov     %r8, %rcx
    imul    %r12, %rcx          // k*nl
    add     %r11, %rcx
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %r14, %r8
    jl      .Lloop_k3

    // Store G[i][j]
    mov     -48(%rbp), %rax
    mov     %r10, %rcx
    imul    %r12, %rcx          // i*nl
    add     %r11, %rcx
    movsd   %xmm0, (%rax,%rcx,8)

    inc     %r11
    cmp     %r12, %r11
    jl      .Lloop_j3
    inc     %r10
    cmp     %r13, %r10
    jl      .Lloop_i3

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
