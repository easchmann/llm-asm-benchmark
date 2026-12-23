    .text
    .globl mm2
    .type mm2, @function
mm2:
    // Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    // Save stack pointer and subtract 8 to align to 16 bytes for movaps
    // (pushes: 5 regs -> 40 bytes; ret addr 8; saved rbp 8. Total 56 from entry.
    // After sub 8 -> 64 total, aligned.)
    subq    $8, %rsp

    // Load stack arguments
    // mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
    // Stack args: tmp(1), A(2), B(3), C(4), D(5)
    // alpha is xmm0 (double), beta is xmm1 (double)
    movq    16(%rbp), %r15        // r15 = tmp (stack arg 1)
    movq    24(%rbp), %r14        // r14 = A   (stack arg 2)
    movq    32(%rbp), %r13        // r13 = B   (stack arg 3)
    movq    40(%rbp), %r12        // r12 = C   (stack arg 4)
    movq    48(%rbp), %rbx        // rbx = D   (stack arg 5)

    // Broadcast alpha to ymm15 (but we'll use xmm for SSE2 compatibility
    // and use packed ops with SSE2, but here we'll use AVX).
    // We'll use AVX with ymm for the loops.
    vbroadcastsd %xmm0, %ymm15    // ymm15 = alpha (4 doubles)
    vbroadcastsd %xmm1, %ymm14    // ymm14 = beta (4 doubles)

    // rdi = ni (saves)
    // rsi = nj
    // rdx = nk
    // rcx = nl
    // We will use these as loop limits.
    // Keep ni, nj, nk, nl in registers and use other registers for pointers.
    
    // Save ni, nj, nk, nl since they are caller-saved in some contexts
    // rdi=ni, rsi=nj, rdx=nk, rcx=nl - we will use these directly for loop counters
    // Actually, we won't clobber loop limit registers if we use other regs for indices.
    
    // ============================================================
    // First loop: compute tmp[i*nj + j] = alpha * sum_k A[i*nk+k]*B[k*nj+j]
    // ============================================================
    
    // We'll compute tmp row by row. For each i, for each j in blocks of 4.
    // tmp is ni x nj. A is ni x nk. B is nk x nj.
    
    // Registers:
    // rdi = ni
    // rsi = nj
    // rdx = nk
    // rcx = nl
    // r15 = tmp (pointer base)
    // r14 = A
    // r13 = B
    // r12 = C
    // rbx = D
    // r8 = i (outer loop)
    // r9 = j (middle/inner loop)
    // r10 = k (inner)
    // r11 = row pointers

    // Store nj and nk for calculations
    movq    %rsi, %r8             // r8 = nj (saved) - we'll reuse r8 later for i
    movq    %rdx, %r9             // r9 = nk (saved) - we'll reuse r9 later
    
    // Actually let's use stack to save nj and nk
    pushq   %rdi                  // save ni on stack
    pushq   %rsi                  // save nj on stack
    pushq   %rdx                  // save nk on stack
    pushq   %rcx                  // save nl on stack
    
    // Now:
    // [rsp+24] = ni
    // [rsp+16] = nj
    // [rsp+8]  = nk
    // [rsp+0]  = nl
    // Stack is 8 more bytes pushed, still 16-byte aligned total? 
    // Initial: 56 + 8 = 64 (aligned). After 4 pushes: 64 + 32 = 96? Not 16-aligned.
    // But we use movaps which requires 16-byte alignment!
    // Let's use movups instead (unaligned).
    // Actually, let's adjust: use one more push or sub to realign.
    subq    $8, %rsp              // aligned again (was 96, now 104? No...)
    // Let's not worry and use movups/vmovups instead of movaps/movaps.
    addq    $8, %rsp              // undo the sub, just use vmovups

    // Now get nj and nk into registers for use
    movq    8(%rsp), %rdx         // rdx = nk (saves)
    movq    16(%rsp), %rsi        // rsi = nj (saves)

    // Pre-compute nj * 8 for strides
    // We'll compute these as needed using leaq.

    // i loop (outer): r8 = i
    xorq    %r8, %r8
.Li_loop:
    movq    24(%rsp), %r10        // r10 = ni
    cmpq    %r10, %r8
    jge     .Li_loop_end

    // Row pointers
    // A_row = r14 + r8 * nk * 8
    movq    %r8, %rax
    imulq   %rdx, %rax            // rax = i * nk
    leaq    (%r14, %rax, 8), %rax // rax = A + i*nk (pointer to A[i][0])
    movq    %rax, %r11            // r11 = A_row

    // tmp_row = r15 + r8 * nj * 8
    movq    %r8, %r9
    imulq   %rsi, %r9             // r9 = i * nj
    leaq    (%r15, %r9, 8), %r9   // r9 = tmp_row

    // j loop (middle): we process j in blocks of 4
    // For each j block, we compute sum over k of A[i][k] * B[k][j..j+3]
    // Then multiply by alpha and store to tmp.
    
    xorq    %rcx, %rcx            // rcx = j (0-based)
.Lj_loop:
    cmpq    %rsi, %rcx
    jge     .Lj_loop_end

    // Check if j + 4 > nj -> handle tail
    movq    %rsi, %r10
    subq    %rcx, %r10            // r10 = nj - j
    cmpq    $4, %r10
    jl      .Lj_tail

    // --- Process 4 doubles at j ---
    // Compute tmp[i][j..j+3] = sum_k A[i][k] * B[k][j..j+3]
    
    // We accumulate in ymm0..ymm1 (but we only need 1 ymm for 4 doubles)
    // For each k, load A[i][k] singlets, broadcast to ymm, multiply with B[k][j..j+3]
    
    vxorpd  %ymm0, %ymm0, %ymm0   // acc = 0
    
    // k loop
    xorq    %r10, %r10            // r10 = k
.Lk_loop_4:
    cmpq    %rdx, %r10
    jge     .Lk_loop_4_end
    
    // Load A[i][k] (single double), broadcast to ymm
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax            // wait, that's wrong
    // Actually A index = i * nk + k
    // Let me recompute: A_row pointer r11 is A[i][0], so A[i][k] = *(r11 + k)
    vmovsd  (%r11, %r10, 8), %xmm1      // xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm2            // ymm2 = A[i][k] repeated 4x
    
    // Load B[k][j..j+3]
    // B_row = r13 + k * nj * 8
    movq    %r10, %rax
    imulq   %rsi, %rax           // rax = k * nj
    leaq    (%r13, %rax, 8), %rax // rax = B[k][j..j+3] base
    vmovupd (%rax, %rcx, 8), %ymm3 // ymm3 = B[k][j..j+3]
    
    vfmadd231pd %ymm2, %ymm3, %ymm0  // ymm0 += A[i][k] * B[k][j..j+3]
    
    incq    %r10
    jmp     .Lk_loop_4

.Lk_loop_4_end:
    // Multiply by alpha
    vmulpd  %ymm15, %ymm0, %ymm0
    
    // Store to tmp[i][j..j+3]
    vmovupd %ymm0, (%r9, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .Lj_loop

.Lj_tail:
    // j tail: handle remaining nj - j elements (1, 2, or 3)
    // We'll just fall through to scalar code
    
.Lj_scalar:
    cmpq    %rsi, %rcx
    jge     .Lj_loop_end
    
    // Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10    // r10 = k
.Lk_scalar:
    cmpq    %rdx, %r10
    jge     .Lk_scalar_end
    
    vmovsd  (%r11, %r10, 8), %xmm1      // A[i][k]
    
    movq    %r10, %rax
    imulq   %rsi, %rax
    vmovsd  (%r13, %rax, 8), %xmm2       // wrong - B[k][j] = B + k*nj + j
    // Actually B[k][j] = *(B + k*nj*8 + j*8) = *(B + (k*nj + j)*8)
    // Let me use: leaq (r13 + k*nj*8) -> then + j*8
    
    // Redo properly:
    pushq   %rax
    movq    %r10, %rax
    imulq   %rsi, %rax           // rax = k * nj
    addq    %rcx, %rax           // rax = k * nj + j
    vmovsd  (%r13, %rax, 8), %xmm2  // B[k][j]
    popq    %rax
    
    vmulsd  %xmm1, %xmm2, %xmm1  // A[i][k] * B[k][j]
    vaddsd  %xmm0, %xmm1, %xmm0  // acc += ...
    
    incq    %r10
    jmp     .Lk_scalar

.Lk_scalar_end:
    vmulsd  %xmm15, %xmm0, %xmm0  // * alpha (prompt: xmm15 lower 64 bits = alpha)
    // Actually xmm15 was set via vbroadcastsd - lower double = alpha
    // Use vmulsd with xmm15: alpha * tmp_sum
    vmovsd  %xmm0, (%r9, %rcx, 8)  // tmp[i][j] = result
    
    incq    %rcx
    jmp     .Lj_scalar

.Lj_loop_end:
    incq    %r8
    jmp     .Li_loop

.Li_loop_end:

    // ============================================================
    // Second loop: D[i][l] = beta * D[i][l] + sum_k tmp[i][k] * C[k][l]
    // ============================================================
    
    // Reload ni, nj, nk, nl from stack
    movq    24(%rsp), %r8         // r8 = ni
    movq    16(%rsp), %rsi        // rsi = nj
    movq    8(%rsp), %rdx         // rdx = nk (not needed here)
    movq    0(%rsp), %r10         // r10 = nl
    
    // r8 = ni, rsi = nj (but we need rsi for other), r10 = nl
    // Let's reload:
    // We'll use the stack positions directly.
    
    xorq    %r8, %r8              // r8 = i
.Li2_loop:
    movq    24(%rsp), %rax        // rax = ni (limit)
    cmpq    %rax, %r8
    jge     .Li2_loop_end
    
    // tmp_row = r15 + i*nj*8
    movq    %r8, %r11
    imulq   16(%rsp), %r11        // r11 = i * nj
    leaq    (%r15, %r11, 8), %r11 // r11 = tmp_row
    
    // D_row = rbx + i*nl*8
    movq    %rsp, %rax
    movq    %r8, %r9
    imulq   (%rax), %r9           // r9 = i * nl
    leaq    (%rbx, %r9, 8), %r9   // r9 = D_row
    
    // l loop
    xorq    %rcx, %rcx            // rcx = l
.Ll_loop:
    movq    0(%rsp), %rax         // rax = nl
    cmpq    %rax, %rcx
    jge     .Ll_loop_end
    
    // Check l + 4 > nl -> tail
    movq    0(%rsp), %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Ll_tail
    
    // --- Process 4 l's ---
    // D[i][l..l+3] = beta * D[i][l..l+3] + sum_k tmp[i][k] * C[k][l..l+3]
    
    // Load D[i][l..l+3], multiply by beta
    vmovupd (%r9, %rcx, 8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0   // ymm0 = beta * D[i][l..l+3]
    
    // acc = ymm0
    // for each k: acc += tmp[i][k] * C[k][l..l+3]
    xorq    %r10, %r10             // r10 = k
    movq    16(%rsp), %rdi         // rdi = nj (limit for k)
.Lk2_loop_4:
    cmpq    %rdi, %r10
    jge     .Lk2_loop_4_end
    
    // tmp[i][k] = *(r11 + k*8)
    vmovsd  (%r11, %r10, 8), %xmm1
    vbroadcastsd %xmm1, %ymm2
    
    // C[k][l..l+3]
    movq    %r10, %rax
    imulq   0(%rsp), %rax          // rax = k * nl
    leaq    (%r12, %rax, 8), %rax  // rax = C[k][0]
    vmovupd (%rax, %rcx, 8), %ymm3 // C[k][l..l+3]
    
    vfmadd231pd %ymm2, %ymm3, %ymm0
    
    incq    %r10
    jmp     .Lk2_loop_4

.Lk2_loop_4_end:
    vmovupd %ymm0, (%r9, %rcx, 8)
    addq    $4, %rcx
    jmp     .Ll_loop

.Ll_tail:
    movq    0(%rsp), %rax
    cmpq    %rax, %rcx
    jge     .Ll_loop_end
    
    // D[i][l] = beta * D[i][l] + sum_k tmp[i][k] * C[k][l]
    vmovsd  (%r9, %rcx, 8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0   // beta * D[i][l]
    
    xorq    %r10, %r10
    movq    16(%rsp), %rdi         // rdi = nj
.Lk2_scalar:
    cmpq    %rdi, %r10
    jge     .Lk2_scalar_end
    
    vmovsd  (%r11, %r10, 8), %xmm1   // tmp[i][k]
    
    // C[k][l]
    movq    %r10, %rax
    imulq   0(%rsp), %rax           // k * nl
    addq    %rcx, %rax              // + l
    vmovsd  (%r12, %rax, 8), %xmm2   // C[k][l]
    
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    
    incq    %r10
    jmp     .Lk2_scalar

.Lk2_scalar_end:
    vmovsd  %xmm0, (%r9, %rcx, 8)
    incq    %rcx
    jmp     .Ll_tail

.Ll_loop_end:
    incq    %r8
    jmp     .Li2_loop

.Li2_loop_end:

    // Restore stack
    addq    $32, %rsp             // pop the 4 pushes (ni, nj, nk, nl)
    // subq $8 was undone earlier? Let's check stack state.
    // Before pushes: we had subq $8, then added back $8. So stack is back to the
    // state right after pushq r15. Then we did 4 pushes. So now we need to pop 4.
    // Hmm wait, let me re-trace.
    // Initially: pushq rbp, movq rsp,rbp, pushq rbx, r12, r13, r14, r15
    // Then subq $8, then later addq $8 (net 0)
    // Then pushq rdi, rsi, rdx, rcx (4 pushes = 32 bytes)
    // So to return: addq $32, %rsp - that removes the 4 pushes
    // Then pop all saved regs and leave.
    
    vzeroupper
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
