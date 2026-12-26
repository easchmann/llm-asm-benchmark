    .text
    .globl mm3
    .type mm3, @function

// void mm3(long ni, long nj, long nk, long nl, long nm,
//         double *E, const double *A, const double *B,
//         double *F, const double *C, const double *D,
//         double *G)
//
// Arguments:
//   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
//   r9  = E
//   Stack: 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F,
//          32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              // align stack to 16 bytes

    // Load stack arguments into callee-saved registers
    movq    16(%rbp), %r10        // A
    movq    24(%rbp), %r11        // B
    movq    32(%rbp), %r12        // F
    movq    40(%rbp), %r13        // C
    movq    48(%rbp), %r14        // D
    movq    56(%rbp), %r15        // G

    // Save dimensions in callee-saved registers
    movq    %rdi, %rbx            // ni
    // rsi = nj stays
    movq    %rdx, %rdi            // save nk in rdi (will be clobbered)
    movq    %rcx, %rdx            // save nl in rdx

    // Save original arguments we need later
    movq    %rsi, %rcx            // nj

    // Now:
    //   rbx = ni, rcx = nj, rdi = nk, rdx = nl, r8 = nm
    //   r9  = E, r10 = A, r11 = B, r12 = F, r13 = C, r14 = D, r15 = G

    // ------------------------------------------------------------------
    // Step 1: Compute E = A * B   (ni x nj)
    // ------------------------------------------------------------------
    // Use: rdi = i, rsi = j, rax = k (volatile)
    // Keep ni=rbx, nj=rcx, nk in a callee-saved reg
    movq    %rdi, %rdx            // nk -> rdx (will be used for k loop)
    
    xorl    %edi, %edi            // i = 0
.L1_i:
    cmpq    %rbx, %rdi
    jge     .L1_done_i
    xorl    %esi, %esi            // j = 0
.L1_j:
    cmpq    %rcx, %rsi
    jge     .L1_done_j

    // E[i][j] = 0
    movq    %rdi, %rax
    imulq   %rcx, %rax            // i*nj
    addq    %rsi, %rax            // i*nj + j
    leaq    (%r9,%rax,8), %r8
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r8)

    // k loop: use r8 as k counter (volatile, no calls)
    xorl    %r8d, %r8d            // k = 0
.L1_k:
    cmpq    %rdx, %r8
    jge     .L1_done_k

    // A[i][k]
    movq    %rdi, %rax
    imulq   %rdx, %rax            // i*nk
    addq    %r8, %rax            // i*nk + k
    movsd   (%r10,%rax,8), %xmm1

    // B[k][j]
    movq    %r8, %rax
    imulq   %rcx, %rax            // k*nj
    addq    %rsi, %rax            // k*nj + j
    movsd   (%r11,%rax,8), %xmm2

    // E[i][j] += A[i][k]*B[k][j]
    mulsd   %xmm2, %xmm1
    movsd   (%r8, %rax, 1), %xmm0   // need to recompute index
    // Actually recompute properly:
    movq    %rdi, %rax
    imulq   %rcx, %rax
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%rax,8)

    incq    %r8
    jmp     .L1_k
.L1_done_k:
    incq    %rsi
    jmp     .L1_j
.L1_done_j:
    incq    %rdi
    jmp     .L1_i
.L1_done_i:

    // ------------------------------------------------------------------
    // Step 2: Compute F = C * D   (nj x nl)
    // ------------------------------------------------------------------
    // Need: nj, nl, nm
    // rcx = nj (preserved), rdx = nl, r8d was used but now free
    // r8 = nm, r9 = E, r10 = A, r11 = B, 
    // r12 = F, r13 = C, r14 = D, r15 = G
    
    // Save nm
    movq    %r8, %rax            // nm -> rax (we'll need it)
    movq    %rax, %r8            // keep nm in r8
    
    // Use: rdi = i, rsi = j, rax = k
    // rcx = nj, rdx = nl, r8 = nm, r12 = F, r13 = C, r14 = D
    
    xorl    %edi, %edi            // i = 0
.L2_i:
    cmpq    %rcx, %rdi            // nj
    jge     .L2_done_i
    xorl    %esi, %esi            // j = 0
.L2_j:
    cmpq    %rdx, %rsi            // nl
    jge     .L2_done_j

    // F[i][j] = 0
    movq    %rdi, %rax
    imulq   %rdx, %rax            // i*nl
    addq    %rsi, %rax
    leaq    (%r12,%rax,8), %r9
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r9)

    xorl    %eax, %eax            // k = 0
.L2_k:
    cmpq    %r8, %rax            // nm
    jge     .L2_done_k

    // C[i][k]
    movq    %rdi, %r9
    imulq   %r8, %r9             // i*nm
    addq    %rax, %r9
    movsd   (%r13,%r9,8), %xmm1

    // D[k][j]
    movq    %rax, %r9
    imulq   %rdx, %r9            // k*nl
    addq    %rsi, %r9
    movsd   (%r14,%r9,8), %xmm2

    // F[i][j] += C[i][k]*D[k][j]
    mulsd   %xmm2, %xmm1
    movq    %rdi, %r9
    imulq   %rdx, %r9
    addq    %rsi, %r9
    movsd   (%r12,%r9,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %rax
    jmp     .L2_k
.L2_done_k:
    incq    %rsi
    jmp     .L2_j
.L2_done_j:
    incq    %rdi
    jmp     .L2_i
.L2_done_i:

    // ------------------------------------------------------------------
    // Step 3: Compute G = E * F   (ni x nl)
    // ------------------------------------------------------------------
    // rbx = ni, rcx = nj, rdx = nl
    // r9 = E, r12 = F, r15 = G

    xorl    %edi, %edi            // i = 0
.L3_i:
    cmpq    %rbx, %rdi            // ni
    jge     .L3_done_i
    xorl    %esi, %esi            // j = 0
.L3_j:
    cmpq    %rdx, %rsi            // nl
    jge     .L3_done_j

    // G[i][j] = 0
    movq    %rdi, %rax
    imulq   %rdx, %rax            // i*nl
    addq    %rsi, %rax
    leaq    (%r15,%rax,8), %r8
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r8)

    xorl    %eax, %eax            // k = 0
.L3_k:
    cmpq    %rcx, %rax            // nj
    jge     .L3_done_k

    // E[i][k]
    movq    %rdi, %r8
    imulq   %rcx, %r8            // i*nj
    addq    %rax, %r8
    movsd   (%r9,%r8,8), %xmm1

    // F[k][j]
    movq    %rax, %r8
    imulq   %rdx, %r8            // k*nl
    addq    %rsi, %r8
    movsd   (%r12,%r8,8), %xmm2

    // G[i][j] += E[i][k]*F[k][j]
    mulsd   %xmm2, %xmm1
    movq    %rdi, %r8
    imulq   %rdx, %r8
    addq    %rsi, %r8
    movsd   (%r15,%r8,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%r8,8)

    incq    %rax
    jmp     .L3_k
.L3_done_k:
    incq    %rsi
    jmp     .L3_j
.L3_done_j:
    incq    %rdi
    jmp     .L3_i
.L3_done_i:

    // Restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
