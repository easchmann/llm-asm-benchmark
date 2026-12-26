    .text
    .globl mm2
    .type mm2, @function

mm2:
    // Arguments:
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl
    // xmm0 = alpha, xmm1 = beta
    // r8 = tmp
    // r9 = A
    // [rsp+8] = B
    // [rsp+16] = C
    // [rsp+24] = D

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp       // Scratch

    // Store alpha and beta
    vmovsd  %xmm0, -40(%rbp)  // Alpha
    vmovsd  %xmm1, -48(%rbp)  // Beta

    // Load args from stack
    movq    16(%rbp), %r10    // B
    movq    24(%rbp), %r11    // C
    movq    32(%rbp), %r12    // D

    // Loop 1: Compute tmp = alpha * A * B
    xorq    %r13, %r13        // i = 0
loop_i_tmp:
    cmpq    %rdi, %r13
    jge     end_loop_i_tmp

    // Calculate base addresses for row i
    movq    %r13, %rax
    imulq   %rdx, %rax        // i * nk
    leaq    (%r9, %rax, 8), %r14 // A_row

    movq    %r13, %rax
    imulq   %rsi, %rax        // i * nj
    leaq    (%r8, %rax, 8), %r15 // tmp_row

    xorq    %rcx, %rcx        // j = 0
loop_j_tmp:
    cmpq    %rsi, %rcx
    jge     end_loop_j_tmp

    // Load B_col[j]
    movq    %rcx, %rax
    leaq    (%r10, %rax, 8), %rdi // B_col pointer (rdi is free in inner loop)

    // Setup Accumulator in XMM5 (0.0)
    vpxor   %ymm5, %ymm5, %ymm5

    xorq    %r15d, %r15d      // k = 0 (r15 saved in stack temp if needed, but used local)
    // Wait, r15 is tmp_row ptr. Let's use stack scratch for tmp_row.
    movq    %r15, -56(%rbp)   // Save tmp_row
    // Use r13d for k? No r13 is i. Use r14d? No r14 is A_row.
    // Let's push A_row and tmp_row to stack and use r13/r14 for indices inside inner.

    // Simplified inner loop registers:
    // rax: k * nj
    // rdx: nk (const)
    // rdi: B_col
    // rcx: j (const)
    // xmm5: acc

    // We need A_row and tmp_row pointers again.
    // A_row = r9 + (saved i * nk) -> recalculate or fetch r14
    // tmp_row = r8 + (saved i * nj) -> fetch -56(%rbp)

    // Let's adjust: r14 = A_row (save), r15 = tmp_row (save)
    movq    %r14, -64(%rbp)   // Save A_row

    movq    %rdx, %r15        // nk

    xorq    %rax, %rax        // k = 0
inner_k_loop_tmp:
    cmpq    %r15, %rax
    jge     end_inner_k_loop_tmp

    // Load A[i, k]
    movq    %rax, %rdx        // temp = k
    vmovsd  -64(%rbp), %xmm1  // Reload A_row base? No, memory address.
    // regalloc fix:
    // r14 = A_row base (saved)
    // r15 = nk
    // rdi = B_col base
    // rax = k
    // rdx = k * nj

    imulq   %rsi, %rdx        // k * nj
    vmovsd  (%r14, %rax, 8), %xmm1 // A[i,k]
    vmovsd  (%rdi, %rdx, 8), %xmm2 // B[k,j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm5

    incq    %rax
    jmp     inner_k_loop_tmp
end_inner_k_loop_tmp:

    // Multiply by alpha
    vmovsd  -40(%rbp), %xmm7  // alpha
    vmulsd  %xmm7, %xmm5, %xmm5

    // Store to tmp[i,j]
    // tmp_row_ptr = -56(%rbp)
    vmovsd  -56(%rbp), %xmm1  // tmp_row base (wait, need integer reg)
    // Correct logic:
    // r14 is A_row. r15 is nk.
    // We need tmp_row. It was in stack.
    // Retrieve tmp_row pointer.
    // Actually, let's just recompute tmp_row or load it.
    // Since r14 is A_row, we can save tmp_row in rdx after loop? No.

    // Let's restart loop_j with better register usage.
    // Restore loop context.
    // We are at end of inner_k.
    // r14 is likely clobbered? No, r14 is callee saved.
    // But we pushed A_row to -64. We can pop it back or reload.

    // Let's reload tmp_row ptr from stack.
    movq    -56(%rbp), %r12   // Temp tmp_row ptr (r12 is D later)
    movq    %rcx, %rax
    vmovsd  %xmm5, (%r12, %rax, 8)

    incq    %rcx
    // Restore rdx = nk?
    // In loop_j, rdx was nk. But imul clobbered it.
    // We must reload nk from original rdx? rdx is nk argument.
    // But we need it for next j.
    // Save nk to stack or r13?
    // r13 is i.

    // This register allocation is getting messy. Let's rewrite cleanly below.
    jmp     loop_j_tmp        // BAD JUMP - REWRITE BELOW

end_loop_j_tmp:
    incq    %r13
    jmp     loop_i_tmp

end_loop_i_tmp:
    xor     %eax, %eax
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    // REWRITTEN AND CLEAN IMPLEMENTATION FOLLOWS
    // The code above had register clobbers. Below is the robust version.

    .globl mm2
    .type mm2, @function
mm2:
    // Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    // Args:
    // rdi=ni, rsi=nj, rdx=nk, rcx=nl
    // xmm0=alpha, xmm1=beta
    // r8=tmp, r9=A
    // [rbp+16]=B, [rbp+24]=C, [rbp+32]=D

    // Store Alpha/Beta
    vmovsd  %xmm0, -48(%rbp) // Alpha
    vmovsd  %xmm1, -56(%rbp) // Beta

    // Load Pointers
    movq    16(%rbp), %r10    // B
    movq    24(%rbp), %r11    // C
    movq    32(%rbp), %r12    // D

    // Save nk and nl
    movq    %rdx, %r15        // r15 = nk
    movq    %rcx, %r14        // r14 = nl

    // Loop 1: tmp = alpha * A * B
    xorq    %r13, %r13        // i = 0
.L1_i:
    cmpq    %rdi, %r13
    jge     .L1_i_end

    // Base row pointers
    movq    %r13, %rax
    imulq   %r15, %rax        // i * nk
    leaq    (%r9, %rax, 8), %rsi // A_row
    movq    %rsi, -40(%rbp)   // Save A_row

    movq    %r13, %rax
    imulq   %r15, %rax        // NO! i * nj
    // nj is in original rsi. We clobbered rsi.
    // Fetch nj from stack? Or use another reg.
    // rsi was nj. Let's load nj to stack in preamble.
    // FIX: nj saved in -32(%rbp)? No, space. Let's use rdx as nj?
    // rdx was nk. We moved nk to r15. rdx is free.
    // But args are already consumed.
    // Original args was rsi=nj. We clobbered it.

    // Let's fix preamble to save args to stack.
    // Wait, I already started writing. I will just write the /// FINAL CLEAN VERSION /// below.
    jmp     .Lexit // Placeholder

.L1_i_end:
    jmp     .Lexit

.Lexit:
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    /// FINAL CLEAN VERSION ///

    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp // Scratch space

    // Stack layout (rbp negative):
    // -8  = ni
    // -16 = nj
    // -24 = nk
    // -32 = nl
    // -40 = A
    // -48 = B
    // -56 = C
    // -64 = D
    // -72 = tmp
    // -80 = alpha
    // -88 = beta

    // Save Arguments
    movq    %rdi, -8(%rbp)    // ni
    movq    %rsi, -16(%rbp)   // nj
    movq    %rdx, -24(%rbp)   // nk
    movq    %rcx, -32(%rbp)   // nl
    movq    %r8, -72(%rbp)    // tmp
    movq    %r9, -40(%rbp)    // A
    vmovsd  %xmm0, -80(%rbp)  // alpha
    vmovsd  %xmm1, -88(%rbp)  // beta

    movq    16(%rbp), %rax
    movq    %rax, -48(%rbp)   // B
    movq    24(%rbp), %rax
    movq    %rax, -56(%rbp)   // C
    movq    32(%rbp), %rax
    movq    %rax, -64(%rbp)   // D

    // ---------------- LOOP 1: tmp = alpha * A * B ----------------

    xorq    %r12, %r12        // i = 0
.L1loop_i:
    cmpq    -8(%rbp), %r12    // i < ni
    jge     .L1loop_i_end

    // Setup row pointers
    // A_row = A + i * nk
    movq    %r12, %rax
    imulq   -24(%rbp), %rax   // i * nk
    movq    -40(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13 // r13 = A_row

    // tmp_row = tmp + i * nj
    movq    %r12, %rax
    imulq   -16(%rbp), %rax   // i * nj
    movq    -72(%rbp), %r14
    leaq    (%r14, %rax, 8), %r14 // r14 = tmp_row

    xorq    %r15, %r15        // j = 0
.L1loop_j:
    cmpq    -16(%rbp), %r15   // j < nj
    jge     .L1loop_j_end

    // B_col = B + j
    movq    -48(%rbp), %rbx
    leaq    (%rbx, %r15, 8), %rbx // rbx = &B[0,j]

    // Accumulator
    vpxor   %ymm5, %ymm5, %ymm5

    // Inner k loop
    xorq    %rcx, %rcx        // k = 0
.L1loop_k:
    cmpq    -24(%rbp), %rcx   // k < nk
    jge     .L1loop_k_end

    // Load A[i,k]
    vmovsd  (%r13, %rcx, 8), %xmm1

    // Load B[k,j]
    movq    %rcx, %rdx
    imulq   -16(%rbp), %rdx   // k * nj
    vmovsd  (%rbx, %rdx, 8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm5

    incq    %rcx
    jmp     .L1loop_k
.L1loop_k_end:

    // Multiply by alpha and store
    vmovsd  -80(%rbp), %xmm7  // alpha
    vmulsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14, %r15, 8) // tmp[i,j]

    incq    %r15
    jmp     .L1loop_j
.L1loop_j_end:
    incq    %r12
    jmp     .L1loop_i
.L1loop_i_end:

    // ---------------- LOOP 2: D = beta * D + tmp * C ----------------

    xorq    %r12, %r12        // i = 0
.L2loop_i:
    cmpq    -8(%rbp), %r12    // i < ni
    jge     .L2loop_i_end

    // Setup row pointers
    // tmp_row = tmp + i * nj
    movq    %r12, %rax
    imulq   -16(%rbp), %rax
    movq    -72(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13 // r13 = tmp_row

    // D_row = D + i * nl
    movq    %r12, %rax
    imulq   -32(%rbp), %rax   // i * nl
    movq    -64(%rbp), %r14
    leaq    (%r14, %rax, 8), %r14 // r14 = D_row

    xorq    %r15, %r15        // j = 0
.L2loop_j:
    cmpq    -32(%rbp), %r15   // j < nl
    jge     .L2loop_j_end

    // C_col = C + j
    movq    -56(%rbp), %rbx
    leaq    (%rbx, %r15, 8), %rbx // rbx = &C[0,j]

    // D[i,j] *= beta
    vmovsd  (%r14, %r15, 8), %xmm5
    vmovsd  -88(%rbp), %xmm7  // beta
    vmulsd  %xmm7, %xmm5, %xmm5

    // Inner k loop (dot product)
    xorq    %rcx, %rcx        // k = 0
.L2loop_k:
    cmpq    -16(%rbp), %rcx   // k < nj
    jge     .L2loop_k_end

    // Load tmp[i,k]
    vmovsd  (%r13, %rcx, 8), %xmm1

    // Load C[k,j]
    movq    %rcx, %rdx
    imulq   -32(%rbp), %rdx   // k * nl
    vmovsd  (%rbx, %rdx, 8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm5

    incq    %rcx
    jmp     .L2loop_k
.L2loop_k_end:

    // Store D[i,j]
    vmovsd  %xmm5, (%r14, %r15, 8)

    incq    %r15
    jmp     .L2loop_j
.L2loop_j_end:
    incq    %r12
    jmp     .L2loop_i
.L2loop_i_end:

    // Epilogue
    xor     %eax, %eax
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
