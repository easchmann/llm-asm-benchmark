.globl gemm
    .text

/*
    void gemm(long ni, long nj, long nk,
              double alpha, double beta,
              double *C, const double *A, const double *B);
*/

gemm:
    // Prologue: save callee-saved registers
    pushq    %rbp
    movq     %rsp, %rbp
    pushq    %rbx
    pushq    %r12
    pushq    %r13
    pushq    %r14
    pushq    %r15

    // Arguments mapping (System V AMD64):
    // rdi: ni, rsi: nj, rdx: nk
    // xmm0: alpha (double), xmm1: beta (double)
    // rcx: C (double *), r8: A (const double *), r9: B (const double *)

    // Register allocation:
    // rbx  : ni
    // r12  : nj
    // r13  : C base pointer (C_base)
    // r14  : A base pointer (A_base)
    // r15  : B base pointer (B_base)
    // rdx  : nk
    // xmm0 : alpha (scalar broadcasted to ymm0 for vectorization)
    // xmm1 : beta (scalar broadcasted to ymm3 for vectorization)

    movq     %rdi, %rbx       // rbx = ni
    movq     %rsi, %r12       // r12 = nj
    movq     %rcx, %r13       // r13 = C
    movq     %r8,  %r14       // r14 = A
    movq     %r9,  %r15       // r15 = B

    // Broadcast alpha and beta to 256-bit vectors (4 doubles)
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   // duplicate xmm0 to ymm0 low and high
    vpermilpd    $0, %ymm0, %ymm0         // broadcast within 128-bit lanes
    // Equivalent simpler: broadcast alpha to all 4 doubles
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vbroadcastsd %xmm0, %ymm0             // ymm0 = [alpha, alpha, alpha, alpha]

    vbroadcastsd %xmm1, %ymm3             // ymm3 = [beta, beta, beta, beta]

    xorq     %rdi, %rdi       // i = 0

loop_i:
    cmpq     %rbx, %rdi
    jge      end_i

    // Compute row pointers for C and A
    // C_row = C + i * nj
    movq     %rdi, %rax
    imulq    %r12, %rax       // rax = i * nj
    leaq     (%r13, %rax, 8), %rcx   // rcx = &C[i][0]
    movq     %rcx, %rbp       // Save C_row in rbp (temporarily misuse rbp, restore later)

    // A_row = A + i * nk
    movq     %rdi, %rax
    imulq    %rdx, %rax       // rax = i * nk
    leaq     (%r14, %rax, 8), %rsi   // rsi = &A[i][0]

    // --- Loop 1: Scale C[i,:] by beta ---
    xorq     %rcx, %rcx       // j = 0
loop_scale_j:
    movq     %r12, %rax
    subq     %rcx, %rax       // remaining = nj - j
    cmpq     $4, %rax
    jl       scale_scalar_entry

    // Vectorized scaling (4 doubles)
    leaq     (%rbp, %rcx, 8), %r8     // r8 = &C[i][j]
    vmovupd  (%r8), %ymm4             // load 4 doubles
    vmulpd   %ymm3, %ymm4, %ymm4      // *= beta
    vmovupd  %ymm4, (%r8)             // store
    addq     $4, %rcx
    jmp      loop_scale_j

scale_scalar_entry:
    cmpq     %r12, %rcx
    jge      scale_done

scale_scalar_loop:
    cmpq     %r12, %rcx
    jge      scale_done
    leaq     (%rbp, %rcx, 8), %r8
    vmovsd   (%r8), %xmm4
    vmulsd   %xmm1, %xmm4, %xmm4      // scalar beta mult
    vmovsd   %xmm4, (%r8)
    incq     %rcx
    jmp      scale_scalar_loop

scale_done:

    // --- Loop 2 & 3: C[i,:] += alpha * A[i,k] * B[k,:] over k ---
    xorq     %r8, %r8         // k = 0

loop_k:
    cmpq     %rdx, %r8
    jge      end_k

    // Compute B_row = B + k * nj
    movq     %r8, %rax
    imulq    %r12, %rax       // rax = k * nj
    leaq     (%r15, %rax, 8), %r9   // r9 = &B[k][0]

    // Load A[i,k] and scale by alpha
    vmovsd   (%rsi, %r8, 8), %xmm2  // xmm2 = A[i,k]
    vmulsd   %xmm0, %xmm2, %xmm2    // xmm2 = alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2

    // Inner loop over j
    xorq     %rcx, %rcx       // j = 0
loop_kj:
    movq     %r12, %rax
    subq     %rcx, %rax       // remaining
    cmpq     $4, %rax
    jl       kj_scalar_entry

    // Vectorized: C[j] += scale * B[j]
    leaq     (%rbp, %rcx, 8), %r10   // r10 = &C[i][j]
    leaq     (%r9,  %rcx, 8), %r11   // r11 = &B[k][j]
    vmovupd  (%r10), %ymm4           // load C
    vmovupd  (%r11), %ymm5           // load B
    vmulpd   %ymm2, %ymm5, %ymm5     // scale * B
    vaddpd   %ymm5, %ymm4, %ymm4     // + C
    vmovupd  %ymm4, (%r10)           // store back
    addq     $4, %rcx
    jmp      loop_kj

kj_scalar_entry:
    cmpq     %r12, %rcx
    jge      end_kj

kj_scalar_loop:
    cmpq     %r12, %rcx
    jge      end_kj
    leaq     (%rbp, %rcx, 8), %r10
    leaq     (%r9,  %rcx, 8), %r11
    vmovsd   (%r10), %xmm4
    vmovsd   (%r11), %xmm5
    vmulsd   %xmm2, %xmm5, %xmm5
    vaddsd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm4, (%r10)
    incq     %rcx
    jmp      kj_scalar_loop

end_kj:
    incq     %r8
    jmp      loop_k

end_k:
    incq     %rdi
    jmp      loop_i

end_i:
    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    popq     %rbp
    ret
