    .text
    .globl mm2
    .type mm2, @function

// void mm2(long ni, long nj, long nk, long nl,
//          double alpha, double beta,
//          double *tmp, const double *A, const double *B,
//          const double *C, double *D)
//
// System V AMD64 ABI:
// rdi = ni, rsi = nj, rdx = nk, rcx = nl,
// xmm0 = alpha, xmm1 = beta,
// r8 = tmp, r9 = A,
// stack (rsp) + 8 = B, +16 = C, +24 = D

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // After 6 pushes (48 bytes) + return address (8 bytes) = 56,
    // stack arguments are at rsp+56.
    movq 56(%rsp), %r10          // r10 = B (callee-saved below)
    movq 64(%rsp), %r11          // r11 = C
    movq 72(%rsp), %r12          // r12 = D

    vmovsd %xmm0, mem_alpha(%rip)
    vmovsd %xmm1, mem_beta(%rip)

    // callee-saved regs we keep for the whole function:
    //   r15 = ni, r14 = nj, r13 = nk, rbx = tmp base, rbp = A base
    movq %rdi, %r15
    movq %rsi, %r14
    movq %rdx, %r13
    movq %r8,  %rbx              // rbx = tmp base (never clobbered)
    movq %r9,  %rbp              // rbp = A  (not needed in phase 2)

    // rcx = nl  (not needed in phase 1)
    movq %rcx, %rax              // save nl in rax temporarily? we need reg
    // Use r12 later is D; we need nl. Push/pop strategy:
    // Keep nl in memory so we can fetch it in phase 2.
    movq %rcx, mem_nl(%rip)

    // Also stash B, C, D bases to memory so we can reuse the regs.
    movq %r10, mem_B(%rip)
    movq %r11, mem_C(%rip)
    movq %r12, mem_D(%rip)

    // ---------------- Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------------

    xorq %r8, %r8                // i = 0
phase1_i:
    cmpq %r15, %r8
    jge phase2_start

    movq %r8, %rax
    imulq %r14, %rax             // i*nj
    leaq (%rbx,%rax,8), %r9      // r9 = &tmp[i][0]

    imulq %r13, %rax             // i*nk  (rax was i*nj, recompute)
    movq %r8, %rax
    imulq %r13, %rax             // i*nk
    leaq (%rbp,%rax,8), %r10     // r10 = &A[i][0]

    xorq %r11, %r11              // j = 0
phase1_j:
    cmpq %r14, %r11
    jge phase1_i_next

    // dot product: A[i][*] · B[*][j]
    // B[k][j] at mem_B + (k*nj + j)*8; we walk with stride nj*8.
    vxorpd %xmm0, %xmm0, %xmm0

    movq %r10, %rcx              // rcx = &A[i][0]
    movq mem_B(%rip), %rax
    leaq (%rax,%r11,8), %rdx     // rdx = &B[0][j]

    leaq (,%r14,8), %rsi         // rsi = stride = nj*8
    movq %r13, %rax              // k counter
    testq %rax, %rax
    jle phase1_j_done

phase1_k:
    vmovsd (%rcx), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rcx
    addq %rsi, %rdx
    decq %rax
    jnz phase1_k

phase1_j_done:
    vmulsd mem_alpha(%rip), %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    incq %r11
    jmp phase1_j

phase1_i_next:
    incq %r8
    jmp phase1_i

    // ---------------- Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l] ----------------

phase2_start:
    xorq %r8, %r8                // i = 0
phase2_i:
    cmpq %r15, %r8
    jge done

    movq %r8, %rax
    imulq %r14, %rax             // i*nj
    leaq (%rbx,%rax,8), %r9      // r9 = &tmp[i][0]

    imulq mem_nl(%rip), %rax      // oops: rax is i*nj; we need i*nl.
    // recompute i*nl properly:
    movq %r8, %rax
    imulq mem_nl(%rip), %rax     // i*nl
    movq mem_D(%rip), %rcx
    leaq (%rcx,%rax,8), %r10     // r10 = &D[i][0]

    xorq %r11, %r11              // l = 0
phase2_l:
    cmpq mem_nl(%rip), %r11
    jge phase2_i_next

    // dot product: tmp[i][*] · C[*][l]
    // C[j][l] at mem_C + (j*nl + l)*8; walk with stride nl*8.
    vxorpd %xmm0, %xmm0, %xmm0

    movq %r9, %rcx               // rcx = &tmp[i][0]
    movq mem_C(%rip), %rax
    leaq (%rax,%r11,8), %rdx     // rdx = &C[0][l]

    movq mem_nl(%rip), %rsi
    leaq (,%rsi,8), %rsi         // stride = nl*8
    movq %r14, %rax              // j counter (nj)
    testq %rax, %rax
    jle phase2_l_done

phase2_j2:
    vmovsd (%rcx), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rcx
    addq %rsi, %rdx
    decq %rax
    jnz phase2_j2

phase2_l_done:
    // D[i][l] = beta*D[i][l] + dot
    vmulsd mem_beta(%rip), %xmm1, %xmm1  // (need load first, see below)
    // fix: load D value into a register then multiply
    vmovsd (%r10), %xmm2
    vmulsd mem_beta(%rip), %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq $8, %r10
    incq %r11
    jmp phase2_l

phase2_i_next:
    incq %r8
    jmp phase2_i

done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2

    .bss
    .align 8
mem_alpha: .zero 8
mem_beta:  .zero 8
mem_nl:    .zero 8
mem_B:     .zero 8
mem_C:     .zero 8
mem_D:     .zero 8
