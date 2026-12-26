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

    // We'll compute AB into E (ni x nj)
    // CD into F (nj x nl)
    // Then (AB)(CD) into G (ni x nl)

    mov     %rdi, %rax              // ni
    imul    %rsi, %rax              // ni * nj = size of E
    shl     $3, %rax                // bytes
    lea     (%r9), %r12             // E pointer
    lea     (%rax), %r13            // keep size for later

    // First compute E = A*B
    // E[i,j] = sum_k A[i,k]*B[k,j]
    // loops: i over ni, j over nj, k over nk
    
    xor     %r10d, %r10d            // i = 0
.L_ni_loop:
    xor     %r11d, %r11d            // j = 0
.L_nj_loop_E:
    // zero accumulate
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %r14d, %r14d            // k = 0
    
    // compute dot product for E[i,j]
    mov     %r10, %rax              // i
    imul    %rdx, %rax              // i*nk
    add     %r14, %rax              // + k  => A index
    shl     $3, %rax
    add     8(%rbp), %rax           // A pointer + offset

    mov     %r11, %rcx              // j
    imul    %rdx, %rcx              // j*nk (B is nk x nj so column-major access)
    // B is stored as nk x nj, so B[k,j] at k*nj + j
    mov     %r14, %rdx_tmp
    // We'll swap: use imul for k*nj + j
    mov     %r14, %rbx              // k
    imul    %rsi, %rbx              // k*nj
    add     %r11, %rbx              // + j => B index
    shl     $3, %rbx

    // Instead of computing scalar loop, we'll do 4-way unroll with multiple accumulators
    mov     %rdx, %r15              // nk
    xor     %r14, %r14              // k = 0

.L_k_loop:
    // load A[i,k] and B[k,j]
    mov     8(%rbp), %rax           // A base
    lea     (%r10,%r14,%rax), %rax  // (i*nk + k)*8 + A
    mov     16(%rbp), %rcx          // B base
    lea     (%r14,%rsi,%rcx), %rcx  // (k*nj + j)*8 + B
    // Actually need to compute addresses manually:

    // Compute A[i,k] address
    mov     %r10, %rdx
    imul    %rdx, %rdx              // i*nk
    add     %r14, %rdx              // + k
    shl     $3, %rdx
    add     8(%rbp), %rdx           // A + offset

    // Compute B[k,j] address
    mov     %r14, %rax
    imul    %rsi, %rax              // k*nj
    add     %r11, %rax              // + j
    shl     $3, %rax
    add     16(%rbp), %rax          // B + offset

    vmovsd  (%rdx), %xmm2
    vmovsd  (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    
    inc     %r14
    cmp     %r15, %r14
    jl      .L_k_loop

    // store E[i,j]
    mov     %r10, %rax              // i
    imul    %rsi, %rax              // i*nj
    add     %r11, %rax              // + j
    shl     $3, %rax
    add     %r12, %rax              // E + offset
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rsi, %r11
    jl      .L_nj_loop_E

    inc     %r10
    cmp     %rdi, %r10
    jl      .L_ni_loop

    // Now compute F = C*D (nj x nl)
    // F[i,j] = sum_k C[i,k]*D[k,j]
    // C is nj x nm, D is nm x nl
    // F is nj x nl

    mov     24(%rbp), %r12          // F pointer
    xor     %r10d, %r10d            // i = 0
.L_ni_loop_F:
    xor     %r11d, %r11d            // j = 0
.L_nj_loop_F:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14d, %r14d            // k = 0
    
    // compute F[i,j]
    mov     %r10, %rax              // i
    imul    %r8, %rax               // i*nm (C is nj x nm)
    add     %r14, %rax              // + k => C index
    shl     $3, %rax
    add     32(%rbp), %rax          // C + offset

    mov     %r14, %rbx              // k
    imul    %rcx, %rbx              // k*nl (D is nm x nl)
    add     %r11, %rbx              // + j => D index
    shl     $3, %rbx
    add     40(%rbp), %rbx          // D + offset

    // loop over k
    mov     %r8d, %r15d             // nm
    xor     %r14, %r14
.L_k_F:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rbx), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    
    inc     %r14
    add     $8, %rax                // next k: C[i,k+1]
    add     %rcx, %rbx              // next k: D[k+1,j] = k*nl + j so add nl*8
    // correct: D[k+1,j] = (k+1)*nl + j => += nl*8
    shl     $3, %rcx
    add     %rcx, %rbx
    shr     $3, %rcx
    cmp     %r15, %r14
    jl      .L_k_F

    // store F[i,j]
    mov     %r10, %rax              // i
    imul    %rcx, %rax              // i*nl
    add     %r11, %rax              // + j
    shl     $3, %rax
    add     %r12, %rax              // F + offset
    vmovsd  %xmm0, (%rax)

    inc     %r11
    cmp     %rcx, %r11
    jl      .L_nj_loop_F

    inc     %r10
    cmp     %rsi, %r10
    jl      .L_ni_loop_F

    // Finally compute G = E*F (ni x nl)
    // G[i,j] = sum_k E[i,k]*F[k,j]
    // E is ni x nj, F is nj x nl, G is ni x nl

    mov     48(%rbp), %r12          // G pointer
    mov     %rdi, %r10              // i = 0
.L_ni_G:
    xor     %r11, %r11              // j = 0
.L_nj_G:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14, %r14              // k = 0

    // compute G[i,j]
    mov     %r10, %rax
    imul    %rsi, %rax              // i*nj
    add     %r14, %rax              // + k => E index
    shl     $3, %rax
    add     %r9, %rax               // E + offset

    mov     %r14, %rbx              // k
    imul    %rcx, %rbx              // k*nl
    add     %r11, %rbx              // + j => F index
    shl     $3, %rbx
    add     24(%rbp), %rbx          // F + offset

    mov     %rsi, %r15              // nj
    xor     %r14, %r14
.L_k_G:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rbx), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    
    inc     %r14
    add     $8, %rax                // E[i,k+1] adds 8
    add     %rcx, %rbx              // F[k+1,j] adds nl*8
    shl     $3, %rcx
    add     %rcx, %rbx
    shr     $3, %rcx
    cmp     %r15, %r14
    jl      .L_k_G

    // store G[i,j]
    mov     %r10, %rax
    imul    %rcx, %rax              // i*nl
    add     %r11, %rax
    shl     $3, %rax
    add     %r12, %rax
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
