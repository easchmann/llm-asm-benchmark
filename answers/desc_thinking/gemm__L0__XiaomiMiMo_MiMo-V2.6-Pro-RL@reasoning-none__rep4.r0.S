.global gemm
    .text
/*
    void gemm(long ni, long nj, long nk,
              double alpha, double beta,
              double *C, const double *A, const double *B);
*/

gemm:
    // Arguments:
    // rdi: ni, rsi: nj, rdx: nk
    // xmm0: alpha, xmm1: beta
    // rcx: C, r8: A, r9: B

    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Non-volatile registers allocation:
    // rbx: param ni
    // r12: param nj
    // r13: param C
    // r14: param A
    // r15: param B
    movq    %rdi, %rbx        // ni
    movq    %rsi, %r12        // nj
    movq    %rcx, %r13        // C
    movq    %r8,  %r14        // A
    movq    %r9,  %r15        // B

    // Volatile registers allocation:
    // rdx: nk
    // xmm0: alpha
    // xmm1: beta
    // xmm2: broadcast A[i,k] (vector)
    // xmm3: broadcast beta (vector)

    // Broadcast beta to a YMM register for vectorization
    vmovddup %xmm1, %ymm3

    xorq    %rdi, %rdi        // i = 0
loop_i:
    cmpq    %rbx, %rdi
    jge     end_i

    // --- Inner Loop 1: Scale C row by beta ---
    // C[i*nj : i*nj+nj] *= beta
    xorq    %rsi, %rsi        // j = 0
    movq    %r13, %rcx        // rcx = C + i*nj (initially C + 0)
    leaq    (%r13, %rdi, 8), %rcx // Hmm, index is i*nj. Let's do rcx = C.
    // Correct calculation of row pointer for C
    // C_ptr = C + i * nj * 8
    movq    %rdi, %rax
    imulq   %r12, %rax        // rax = i * nj
    leaq    (%r13, %rax, 8), %rcx // rcx = &C[i][0]

loop_scale_j:
    movq    %r12, %rax        // nj
    subq    %rsi, %rax        // remaining
    cmpq    $4, %rax
    jl      loop_scale_scalar

    // Vectorized scaling (AVX 256-bit, 4 doubles)
    vmulpd  (%rcx), %ymm3, %ymm4
    vmovupd %ymm4, (%rcx)
    addq    $4, %rsi
    addq    $32, %rcx         // 4 doubles * 8 bytes
    jmp     loop_scale_j

loop_scale_scalar:
    cmpq    %r12, %rsi
    jge     scale_done

    movsd   (%rcx), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, (%rcx)
    incq    %rsi
    addq    $8, %rcx
    jmp     loop_scale_scalar
scale_done:

    // --- Inner Loop 2: C += alpha * A[i,k] * B[k,:] ---
    xorq    %rdx, %rdx        // k = 0
    // Compute &A[i][0]
    movq    %rdi, %rax
    imulq   %rdx, %rax        // i * nk. Wait, rdx is k. Need nk.
    // Wait, rdx was nk originally but I overwrote with k. 
    // But nk is not saved in a callee-saved reg. It is in rdx originally.
    // I need to preserve nk.

    // High level check: I overwrote rdx with 0 immediately in loop_scale_j? No, rdx holds nk.
    // In loop_scale_j I used rax and rcx. rdx is safe.
    // So rdx is still nk.

loop_k:
    cmpq    %rdx, %k          // K counter. Let's use r8 for k, rdx for nk.
    // Re-establish k register. Let's use r8 for k.
    xorq    %r8, %r8

loop_k_real:
    cmpq    %rdx, %r8
    jge     end_k

    // Compute ptr_b = &B[k][0]
    movq    %r8, %rax
    imulq   %r12, %rax        // k * nj
    leaq    (%r15, %rax, 8), %r9 // r9 = &B[k][0]

    // Load A[i][k]
    // ptr_a = &A[i][0] + k
    movq    %rdi, %rax
    imulq   %rdx, %rax        // i * nk
    addq    %r8, %rax         // i*nk + k
    vmovsd  (%r14, %rax, 8), %xmm2
    // Broadcast A[i,k]
    vshufpd $0, %xmm2, %xmm2, %xmm2
    vmovddup %xmm2, %ymm2

    // Multiply by alpha vector
    vmulpd  %ymm0, %ymm2, %ymm2  // Wait, alpha is double scalar, need broadcast.
    // My mistake. alpha is passed in xmm0.
    vmovddup %xmm0, %ymm0   // Broadcast alpha into ymm0 once (can optimize later)
    vmulpd  %ymm0, %ymm2, %ymm2 // scale = alpha * A[i,k]

    // Reset C ptr and j counter
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rcx // &C[i][0]
    xorq    %rsi, %rsi        // j = 0

loop_kj:
    movq    %r12, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      loop_kj_scalar

    // Vector add (4 doubles)
    vmovupd (%rcx), %ymm4      // Load C
    vmovupd (%r9),  %ymm5      // Load B
    vmulpd  %ymm2, %ymm5, %ymm5 // scale * B
    vaddpd  %ymm5, %ymm4, %ymm4 // + C
    vmovupd %ymm4, (%rcx)      // Store C

    addq    $4, %rsi
    addq    $32, %rcx
    addq    $32, %r9
    jmp     loop_kj

loop_kj_scalar:
    cmpq    %r12, %rsi
    jge     end_kj

    vmovsd  (%rcx), %xmm4
    vmovsd  (%r9),  %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)

    incq    %rsi
    addq    $8, %rcx
    addq    $8, %r9
    jmp     loop_kj_scalar
end_kj:

    incq    %r8
    jmp     loop_k_real
end_k:

    incq    %rdi
    jmp     loop_i

end_i:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
