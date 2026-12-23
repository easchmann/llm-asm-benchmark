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
//   stack: 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F,
//          32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              // align stack

    // Save arguments that come from stack
    movq    16(%rbp), %r10        // A
    movq    24(%rbp), %r11        // B
    movq    32(%rbp), %r12        // F
    movq    40(%rbp), %r13        // C
    movq    48(%rbp), %r14        // D
    movq    56(%rbp), %r15        // G

    // We have in registers:
    //   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    //   r9  = E
    //   r10 = A, r11 = B, r12 = F, r13 = C, r14 = D, r15 = G

    // ------------------------------------------------------------------
    // Step 1: Compute E = A * B   (ni x nj)
    // ------------------------------------------------------------------
    // Keep ni, nj, nk in callee-saved regs
    movq    %rdi, %rbx            // ni
    movq    %rsi, %r12            // nj
    movq    %rdx, %r13            // nk

    // Use r8 for k, r14 for i, r15 for j temporarily
    // We'll save nm and pointers elsewhere if needed but since no calls,
    // we can just use registers.
    // For clarity, we'll just use callee-saved regs for dimensions.

    // Actually, we already have dimensions in rbx, r12, r13.
    // Let's use rdi = i, rsi = j, rdx = k for loops (volatile but no calls)

    movq    %r9, %r8              // E
    movq    %r10, %r9             // A
    movq    %r11, %r10            // B
    // r8=E, r9=A, r10=B, r11 = C? no, r11 was B, we already moved.
    // We still have r12=F, r13=C, r14=D, r15=G but we need our own regs.
    // Let's set up: 
    //   rbx=ni, r12=nj, r13=nk
    //   r8=E, r9=A, r10=B
    // We'll use rdi, rsi, rdx for i,j,k

    xorl    %edi, %edi            // i = 0
.L1_i:
    cmpq    %rbx, %rdi
    jge     .L1_done_i
    xorl    %esi, %esi            // j = 0
.L1_j:
    cmpq    %r12, %rsi
    jge     .L1_done_j

    // E[i][j] = 0
    movq    %rdi, %rax
    imulq   %r12, %rax            // i*nj
    addq    %rsi, %rax            // i*nj + j
    leaq    (%r8,%rax,8), %rcx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)

    xorl    %edx, %edx            // k = 0
.L1_k:
    cmpq    %r13, %rdx
    jge     .L1_done_k

    // A[i][k]
    movq    %rdi, %rax
    imulq   %r13, %rax            // i*nk
    addq    %rdx, %rax            // i*nk + k
    movsd   (%r9,%rax,8), %xmm1

    // B[k][j]
    movq    %rdx, %rax
    imulq   %r12, %rax            // k*nj
    addq    %rsi, %rax            // k*nj + j
    movsd   (%r10,%rax,8), %xmm2

    // E[i][j] += A[i][k]*B[k][j]
    movq    %rdi, %rax
    imulq   %r12, %rax
    addq    %rsi, %rax
    movsd   (%r8,%rax,8), %xmm0
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rax,8)

    incq    %rdx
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
    // r12 = nj (unchanged), r13 = nk (no longer needed)
    movq    %r13, %r14            // save nk? no, we need nl
    // rcx = nl still in rcx? we haven't touched rcx. Good.
    // r8 = nm still in r8? we haven't touched r8? Actually we didn't save nm.
    // We need nm, nl for this loop. Save them now.
    // From args: rcx=nl, r8=nm
    // Let's save: r14 = nl, r13 = nm
    movq    %rcx, %r14            // nl
    movq    %r8, %r13             // nm

    // F is at r12 (original r12 held F)
    // But r12 now holds nj? Wait, we saved nj in r12, but then we didn't overwrite it.
    // Actually r12 still holds nj. We need F pointer. We saved it earlier in r12? No.
    // Let's re-load F from stack.
    movq    32(%rbp), %r11        // F
    movq    40(%rbp), %r9         // C
    movq    48(%rbp), %r10        // D

    // Now:
    //   r12 = nj, r14 = nl, r13 = nm
    //   r11 = F, r9 = C, r10 = D

    xorl    %edi, %edi            // i = 0 (i < nj)
.L2_i:
    cmpq    %r12, %rdi
    jge     .L2_done_i
    xorl    %esi, %esi            // j = 0 (j < nl)
.L2_j:
    cmpq    %r14, %rsi
    jge     .L2_done_j

    // F[i][j] = 0
    movq    %rdi, %rax
    imulq   %r14, %rax            // i*nl
    addq    %rsi, %rax
    leaq    (%r11,%rax,8), %rcx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)

    xorl    %edx, %edx            // k = 0 (k < nm)
.L2_k:
    cmpq    %r13, %rdx
    jge     .L2_done_k

    // C[i][k]
    movq    %rdi, %rax
    imulq   %r13, %rax            // i*nm
    addq    %rdx, %rax
    movsd   (%r9,%rax,8), %xmm1

    // D[k][j]
    movq    %rdx, %rax
    imulq   %r14, %rax            // k*nl
    addq    %rsi, %rax
    movsd   (%r10,%rax,8), %xmm2

    // F[i][j] += C[i][k]*D[k][j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm0
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rax,8)

    incq    %rdx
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
    // E is in r8, F is in r11, G is at 56(%rbp)
    // Dimensions: ni=rbx, nl=r14, nj=r12
    movq    56(%rbp), %r9         // G

    xorl    %edi, %edi            // i = 0
.L3_i:
    cmpq    %rbx, %rdi
    jge     .L3_done_i
    xorl    %esi, %esi            // j = 0
.L3_j:
    cmpq    %r14, %rsi
    jge     .L3_done_j

    // G[i][j] = 0
    movq    %rdi, %rax
    imulq   %r14, %rax            // i*nl
    addq    %rsi, %rax
    leaq    (%r9,%rax,8), %rcx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)

    xorl    %edx, %edx            // k = 0 (k < nj)
.L3_k:
    cmpq    %r12, %rdx
    jge     .L3_done_k

    // E[i][k]
    movq    %rdi, %rax
    imulq   %r12, %rax            // i*nj
    addq    %rdx, %rax
    movsd   (%r8,%rax,8), %xmm1

    // F[k][j]
    movq    %rdx, %rax
    imulq   %r14, %rax            // k*nl
    addq    %rsi, %rax
    movsd   (%r11,%rax,8), %xmm2

    // G[i][j] += E[i][k]*F[k][j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    movsd   (%r9,%rax,8), %xmm0
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%rax,8)

    incq    %rdx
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
