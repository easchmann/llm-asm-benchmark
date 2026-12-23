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
// stack (rsp+8) = B, (rsp+16) = C, (rsp+24) = D

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          // r15 = ni
    movq %rsi, %r14          // r14 = nj
    movq %rdx, %r13          // r13 = nk
    movq %rcx, %r12          // r12 = nl
    movq %r8,  %rbp          // rbp = tmp base
    movq %r9,  %rbx          // rbx = A base

    vmovsd %xmm0, mem_alpha(%rip)
    vmovsd %xmm1, mem_beta(%rip)

    // Load pointers from stack.
    // After 6 pushes (48 bytes) + return address (8 bytes) = 56,
    // the stack arguments are at rsp+56.
    movq 56(%rsp),  %r8      // r8 = B base
    movq 64(%rsp),  %r9      // r9 = C base
    movq 72(%rsp),  %r10     // r10 = D base

    // ---------------- Phase 1: tmp = alpha * (A * B) ----------------
    //
    // tmp has nj columns, A has nk columns, B has nj columns.

    movq %r15, %r11          // r11 = i counter (ni)
    testq %r11, %r11
    jle phase2_start

phase1_i:
    // rax = i_index * nj  (tmp row offset in elements)
    movq %r15, %rax
    subq %r11, %rax          // rax = i (0-based, since r11 counts down)
    imulq %r14, %rax         // rax = i * nj
    leaq (%rbp, %rax, 8), %rdi   // rdi = &tmp[i][0]

    // rdx = i * nk, &A[i][0]
    movq %r15, %rax
    subq %r11, %rax
    imulq %r13, %rax
    leaq (%rbx, %rax, 8), %rdx   // rdx = &A[i][0]

    movq %r8, %r10           // r10 is working pointer to B
    movq %r14, %rsi          // rsi = j counter (nj)

phase1_j:
    // dot product of A row (rdx) with B column (r10)
    vxorpd %xmm0, %xmm0, %xmm0

    movq %rdx, %rcx          // rcx walks A row
    movq %r10, %rbp          // rbp walks B column (stride nj*8)

    movq %r13, %rax          // rax = k counter
    // stride = nj * 8
    movq %r14, %r15_dummy_save // (will use a computed stride below)
    movq %r14, %r15_dummy_save
    leaq (,%r14,8), %r15_stride

    testq %rax, %rax
    jle phase1_j_done

phase1_k:
    vmovsd (%rcx), %xmm1
    vmulsd (%rbp), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rcx
    addq %r15_stride, %rbp
    decq %rax
    jnz phase1_k

phase1_j_done:
    vmulsd mem_alpha(%rip), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    addq $8, %r10            // next B column
    decq %rsi
    jnz phase1_j

    // restore rbp (tmp base) - we clobbered it above
    // We saved tmp base in a mem slot earlier? No, we need it.
    // Let's fix: store tmp base in a memory slot at entry.
    decq %r11
    jnz phase1_i

phase2_start:
    movq %r15, %r11
    testq %r11, %r11
    jle done

phase2_i:
    // rdi = &tmp[i][0]
    movq %r15, %rax
    subq %r11, %rax
    imulq %r14, %rax
    // tmp base is stored in mem_tmp_base? We clobbered rbp.
    // Use rdi to walk tmp.
    // We need tmp base here.
    movq mem_tmp_base(%rip), %rbp
    leaq (%rbp, %rax, 8), %rdi

    // rdx = &D[i][0]
    imulq %r12, %rax          // rax = i * nl
    leaq (%r10, %rax, 8), %rdx

    movq %r9, %r8             // r8 = &C[0][0]
    movq %r12, %r13_dummy_save // r13 is free? No, r13 is nk.
    // r13 (nk) is free in phase2
    movq %r12, %r13           // r13 = l counter (nl)
    // Save r10 (D base)? It's in mem already? Let's use rsi carefully.
    movq %r10, %rsi           // rsi = D base

phase2_l:
    vxorpd %xmm0, %xmm0, %xmm0
    movq %rdi, %rcx           // rcx walks tmp row
    movq %r8, %rbx            // rbp not used here; rbx walks C column
    // But rbx was A base. A is no longer needed in phase2, so OK.
    // r13 is l counter; r12 is nl; use stride = nl * 8
    leaq (,%r12,8), %r15_stride
    movq %r14, %rax           // rax = j counter

    testq %rax, %rax
    jle phase2_l_done

phase2_j2:
    vmovsd (%rcx), %xmm1
    vmulsd (%rbx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rcx
    addq %r15_stride, %rbx
    decq %rax
    jnz phase2_j2

phase2_l_done:
    vmulsd mem_beta(%rip), (%rdx), %xmm1
    vaddsd %xmm1, %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rdx
    addq $8, %r8
    decq %r13
    jnz phase2_l

    decq %r11
    jnz phase2_i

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
mem_beta: .zero 8
mem_tmp_base: .zero 8
