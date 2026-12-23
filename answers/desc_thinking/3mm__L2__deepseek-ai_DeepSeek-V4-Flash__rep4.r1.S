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

    // Arguments:
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    // r9 = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F
    // 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    // Compute E = A * B (ni x nj)
    // E[i,j] = sum_k A[i,k] * B[k,j]
    // A is ni x nk, B is nk x nj
    // E stored at r9

    mov     %rdi, %r10              // i = 0
.L_ni_loop_E:
    mov     %rsi, %r11              // j = 0
.L_nj_loop_E:
    vxorpd  %ymm0, %ymm0, %ymm0    // accumulator
    xor     %r14d, %r14d            // k = 0
    
    // Compute addresses for A[i,0] and B[0,j]
    mov     %r10, %rax
    imul    %rdx, %rax              // i*nk
    shl     $3, %rax
    add     8(%rbp), %rax           // A + i*nk*8
    
    mov     %r11, %rbx
    shl     $3, %rbx
    add     16(%rbp), %rbx          // B + j*8

    // Dot product loop
.L_k_loop_E:
    vmovsd  (%rax,%r14,8), %xmm1    // A[i,k]
    vmovsd  (%rbx,%r14,8), %xmm2    // B[k,j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    // B[k,j] is at offset k*nj + j, but we need to step differently
    // Compute next B address: B[k+1,j] = B + (k+1)*nj*8 + j*8
    // So step by nj*8 each iteration
    // Let's handle this with a separate pointer
    inc     %r14
    cmp     %rdx, %r14
    jl      .L_k_loop_E

    // Store E[i,j]
    mov     %r10, %rax
    imul    %rsi, %rax              // i*nj
    add     %r11, %rax              // + j
    shl     $3, %rax
    add     %r9, %rax
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rsi, %r11
    jl      .L_nj_loop_E

    inc     %r10
    cmp     %rdi, %r10
    jl      .L_ni_loop_E

    // Compute F = C * D (nj x nl)
    // F[i,j] = sum_k C[i,k] * D[k,j]
    // C is nj x nm, D is nm x nl
    // F stored at 24(%rbp)

    mov     %rsi, %r10              // i = 0 (outer over nj)
.L_ni_loop_F:
    mov     %rcx, %r11              // j = 0 (outer over nl)
.L_nj_loop_F:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14d, %r14d            // k = 0
    
    // Compute addresses
    mov     %r10, %rax
    imul    %r8, %rax               // i*nm
    shl     $3, %rax
    add     32(%rbp), %rax          // C + i*nm*8
    
    mov     %r11, %rbx
    shl     $3, %rbx
    add     40(%rbp), %rbx          // D + j*8

    mov     %r8, %r15               // nm
.L_k_loop_F:
    vmovsd  (%rax,%r14,8), %xmm1    // C[i,k]
    // D[k,j] = D + k*nl*8 + j*8
    mov     %r14, %rdx_tmp_val      // k
    imul    %rcx, %rdx_tmp_val      // k*nl
    shl     $3, %rdx_tmp_val
    add     %r11, %rdx_tmp_val      // + j
    shl     $3, %rdx_tmp_val
    add     40(%rbp), %rdx_tmp_val  // D base
    vmovsd  (%rdx_tmp_val), %xmm2   // D[k,j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    inc     %r14
    cmp     %r15, %r14
    jl      .L_k_loop_F

    // Store F[i,j]
    mov     %r10, %rax
    imul    %rcx, %rax              // i*nl
    add     %r11, %rax              // + j
    shl     $3, %rax
    add     24(%rbp), %rax
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rcx, %r11
    jl      .L_nj_loop_F

    inc     %r10
    cmp     %rsi, %r10
    jl      .L_ni_loop_F

    // Compute G = E * F (ni x nl)
    // G[i,j] = sum_k E[i,k] * F[k,j]
    // E is ni x nj, F is nj x nl

    mov     %rdi, %r10              // i = 0
.L_ni_loop_G:
    mov     %rcx, %r11              // j = 0
.L_nj_loop_G:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14d, %r14d            // k = 0
    
    // Compute addresses
    mov     %r10, %rax
    imul    %rsi, %rax              // i*nj
    shl     $3, %rax
    add     %r9, %rax               // E + i*nj*8
    
    mov     %r11, %rbx
    shl     $3, %rbx
    add     24(%rbp), %rbx          // F + j*8

    mov     %rsi, %r15              // nj
.L_k_loop_G:
    vmovsd  (%rax,%r14,8), %xmm1    // E[i,k]
    // F[k,j] = F + k*nl*8 + j*8
    mov     %r14, %rdx_tmp_val
    imul    %rcx, %rdx_tmp_val      // k*nl
    shl     $3, %rdx_tmp_val
    add     %r11, %rdx_tmp_val
    shl     $3, %rdx_tmp_val
    add     24(%rbp), %rdx_tmp_val
    vmovsd  (%rdx_tmp_val), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    
    inc     %r14
    cmp     %r15, %r14
    jl      .L_k_loop_G

    // Store G[i,j]
    mov     %r10, %rax
    imul    %rcx, %rax              // i*nl
    add     %r11, %rax              // + j
    shl     $3, %rax
    add     48(%rbp), %rax
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rcx, %r11
    jl      .L_nj_loop_G

    inc     %r10
    cmp     %rdi, %r10
    jl      .L_ni_loop_G

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
