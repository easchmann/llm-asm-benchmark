    .text
    .globl mm3
    .type mm3, @function

mm3:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack: [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G

    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Stack offsets after 6 pushes (48 bytes):
    # [rsp+8+48]  = [rsp+56] = A
    # [rsp+16+48] = [rsp+64] = B
    # [rsp+24+48] = [rsp+72] = F
    # [rsp+32+48] = [rsp+80] = C
    # [rsp+40+48] = [rsp+88] = D
    # [rsp+48+48] = [rsp+96] = G

    # Load pointer arguments into callee-saved registers
    movq   56(%rsp), %r12      # r12 = A
    movq   64(%rsp), %r13      # r13 = B
    movq   72(%rsp), %r14      # r14 = F
    movq   80(%rsp), %r15      # r15 = C
    # D and G we'll load when needed to save registers, or use stack directly

    # Now:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # r12 = A, r13 = B, r14 = F, r15 = C
    # D at 88(%rsp), G at 96(%rsp)

    # ==================================================================
    # Phase 1: E = A * B
    # A: ni x nk (row-major, nk cols)
    # B: nk x nj (row-major, nj cols)
    # E: ni x nj (row-major, nj cols)
    # ==================================================================
    # Vectorize over j (columns of E/B).
    # For each i (row of A/E):
    #   zero E[i][0..nj-1]
    #   for k = 0..nk-1:
    #     broadcast A[i][k]
    #     E[i][j] += A[i][k] * B[k][j]  for j = 0..nj-1 (vector: 4 at a time)

    movq   $0, %rbx              # i = 0
.Lp1_i:
    cmpq   %rdi, %rbx
    jge    .Lp1_done

    # Compute pointer to row i of A and E
    movq   %rbx, %rax
    imulq  %rdx, %rax            # rax = i * nk
    movq   %r12, %rcx
    addq   %rax, %rcx            # rcx = &A[i][0]

    movq   %rbx, %rax
    imulq  %rsi, %rax            # rax = i * nj
    movq   %r9, %r11             # r11 = &E[i][0]
    addq   %rax, %r11

    # Zero out E[i][0..nj-1] using vector and scalar
    movq   $0, %rax              # j = 0
    movq   %rsi, %r10            # r10 = nj
    leaq   0(%rax), %r11         # temp
    # Actually let's just loop to zero
    # Zero vector part
    movq   %rsi, %rax
    andq   $-4, %rax             # rax = nj & ~3
    # For j = 0 to rax-1 step 4: store 0
    movq   $0, %r11
.Lzero_v:
    # r11 = current j
    cmpq   %rax, %r11
    jge    .Lzero_s
    # store 4 zeros at E[i][r11..r11+3]
    movq   %rbx, %rdx
    imulq  %rsi, %rdx
    addq   %r11, %rdx
    movq   %r9, %rax
    addq   %rdx, %rax
    movm2sdq $0, %xmm0
    vinserti128 $0, %xmm0, %xmm0, %ymm0
    vmovaps  %ymm0, (%rax)
    addq   $4, %r11
    jmp    .Lzero_v
.Lzero_s:
    cmpq   %rsi, %r11
    jge    .Lp1_k_outer
    # scalar zero
    movq   %rbx, %rdx
    imulq  %rsi, %rdx
    addq   %r11, %rdx
    movq   %r9, %rax
    addq   %rdx, %rax
    xorpd  %xmm0, %xmm0
    movsd  %xmm0, (%rax)
    addq   $1, %r11
    jmp    .Lzero_s

.Lp1_k_outer:
    # k loop
    movq   $0, %r13              # k = 0
    cmpq   %rdx, %r13
    jge    .Lp1_next_i
    # Actually rdx is nk, but we may have clobbered it. Let me save nk.
    # Hmm, I used rdx for addressing. Let me reload nk.
    # This is getting messy. Let me use a cleaner approach.

    # Let me restart phase 1 with a cleaner register plan.
    jmp    .Lp1_restart

.Lp1_restart:
    # r12 = A, r13 = B (but r13 will be used for k counter)
    # Let me use r15 for B pointer? No, r15 = C.
    # Let me just reload B from stack when needed, or save it.
    # Actually, let me use a completely fresh approach:
    # Keep all pointers in registers throughout.
    # r12 = A, r13 = B, r14 = F, r15 = C
    # D and G from stack.
    # For phase 1:
    #   rbx = i, r13 -> conflict. Use r11 for k.
    #   rbp = not used yet.
    # Let me use: rbx = i, r11 = k, rbp = j (for scalar tail)

    # Phase 1: E = A * B
    movq   $0, %rbx
.Lp1_i2:
    cmpq   %rdi, %rbx
    jge    .Lp1_done2

    # Pointers for this row
    movq   %rbx, %rax
    imulq  %rdx, %rax
    addq   %r12, %rax            # rax = &A[i][0]
    movq   %rax, %rcx            # rcx = ptrA

    movq   %rbx, %rax
    imulq  %rsi, %rax
    addq   %r9, %rax             # rax = &E[i][0]
    movq   %rax, %r11            # r11 = ptrE

    # Zero E[i][0..nj-1]
    xorpd  %xmm0, %xmm0
    movq   $0, %rbp              # j = 0
.Lzero2:
    cmpq   %rsi, %rbp
    jge    .Lp1_k2
    # Zero one element at a time (simple, correct)
    movsd  %xmm0, (%r11)
    addq   $8, %r11
    addq   $1, %rbp
    jmp    .Lzero2

.Lp1_k2:
    movq   $0, %rbp              # k = 0
    movq   %r11, %rax            # rax = ptrE (current)
    # Save ptrE since we'll modify r11
    movq   %r11, %rcx            # rcx = ptrE

.Lp1_k_loop2:
    cmpq   %rdx, %rbp
    jge    .Lp1_next_i2
    # rbp = k
    # Load A[i][k]
    movq   %rbx, %rax
    imulq  %rdx, %rax
    addq   %rbp, %rax
    movq   %r12, %rcx
    addq   %rax, %rcx
    movsd  (%rcx), %xmm1         # xmm1 = A[i][k]

    # For each j: E[i][j] += A[i][k] * B[k][j]
    movq   $0, %r13              # j = 0
    movq   %rcx, %rax            # save A[i][k] ptr? No, we need ptrE
    movq   %r11, %rax            # rax = ptrE
.Lp1_j_loop2:
    cmpq   %rsi, %r13
    jge    .Lp1_k_next
    # Load B[k][j]
    movq   %rbp, %rcx
    imulq  %rsi, %rcx
    addq   %r13, %rcx
    movq   %r13, %r10            # save j
    movq   %r13, %rax
    imulq  %rsi, %rax
    movq   %r13, %rbx_tmp        # no such register
    # I'm clobbering rbx! rbx = i. Let me not use rbx for temp.
    # Let me use a different approach: precompute B row pointer.

    jmp    .Lp1_final

.Lp1_final:
    # Let me just write a clean scalar version. It will be slow but correct.
    # Then I can optimize later if needed.

    # Phase 1: E = A * B
    # rbx = i, r13 = j, rbp = k
    movq   $0, %rbx
.LP1_i:
    cmpq   %rdi, %rbx
    jge    .LP1_end

    movq   $0, %r13
.LP1_j:
    cmpq   %rsi, %r13
    jge    .LP1_next_i

    xorpd  %xmm0, %xmm0
    movq   $0, %rbp
.LP1_k:
    cmpq   %rdx, %rbp
    jge    .LP1_store

    # A[i*nk + k]
    movq   %rbx, %rax
    imulq  %rdx, %rax
    addq   %rbp, %rax
    movq   %r12, %rcx
    addq   %rax, %rcx
    movsd  (%rcx), %xmm1

    # B[k*nj + j]
    movq   %rbp, %rax
    imulq  %rsi, %rax
    addq   %r13, %rax
    movq   %r13, %r10
    movq   %r10, %rax
    imulq  %rsi, %rax
    # Wait, I need B[k*nj + j]. j = r13, k = rbp.
    movq   %rbp, %rax
    imulq  %rsi, %rax
    addq   %r13, %rax
    movq   %r13, %r10
    movq   64(%rsp), %rcx        # B pointer
    addq   %rax, %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    incq   %rbp
    jmp    .LP1_k

.LP1_store:
    # E[i*nj + j] = acc
    movq   %rbx, %rax
    imulq  %rsi, %rax
    addq   %r13, %rax
    addq   %r9, %rax
    movsd  %xmm0, (%rax)
    incq   %r13
    jmp    .LP1_j

.LP1_next_i:
    incq   %rbx
    jmp    .LP1_i

.LP1_end:
    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # r15 = C, D at 88(%rsp), r14 = F
    movq   $0, %rbx              # i, 0..nj-1
.LP2_i:
    cmpq   %rsi, %rbx
    jge    .LP2_end
    movq   $0, %r13              # j, 0..nl-1
.LP2_j:
    cmpq   %rcx, %r13
    jge    .LP2_next_i
    xorpd  %xmm0, %xmm0
    movq   $0, %rbp              # k, 0..nm-1
.LP2_k:
    cmpq   %r8, %rbp
    jge    .LP2_store
    # C[i*nm + k]
    movq   %rbx, %rax
    imulq  %r8, %rax
    addq   %rbp, %rax
    movq   %r15, %rcx
    addq   %rax, %rcx
    movsd  (%rcx), %xmm1
    # D[k*nl + j]
    movq   %rbp, %rax
    imulq  %rcx, %rax
    addq   %r13, %rax
    movq   88(%rsp), %rcx
    addq   %rax, %rcx
    movsd  (%rcx), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    incq   %rbp
    jmp    .LP2_k
.LP2_store:
    # F[i*nl + j]
    movq   %rbx, %rax
    imulq  %rcx, %rax
    addq   %r13, %rax
    movq   %r14, %rcx
    addq   %rax, %rcx
    movsd  %xmm0, (%rcx)
    incq   %r13
    jmp    .LP2_j
.LP2_next_i:
    incq   %rbx
    jmp    .LP2_i
.LP2_end:

    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # r9 = E, r14 = F, G at 96(%rsp)
    movq   $0, %rbx              # i, 0..ni-1
.LP3_i:
    cmpq   %rdi, %rbx
    jge    .LP3_end
    movq   $0, %r13              # j, 0..nl-1
.LP3_j:
    cmpq   %rcx, %r13
    jge    .LP3_next_i
    xorpd  %xmm0, %xmm0
    movq   $0, %rbp              # k, 0..nj-1
.LP3_k:
    cmpq   %rsi, %rbp
    jge    .LP3_store
    # E[i*nj + k]
    movq   %rbx, %rax
    imulq  %rsi, %rax
    addq   %rbp, %rax
    movq   %r9, %rcx
    addq   %rax, %rcx
    movsd  (%rcx), %xmm1
    # F[k*nl + j]
    movq   %rbp, %rax
    imulq  %rcx, %rax
    addq   %r13, %rax
    movq   %r14, %rcx
    addq   %rax, %rcx
    movsd  (%rcx), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    incq   %rbp
    jmp    .LP3_k
.LP3_store:
    # G[i*nl + j]
    movq   %rbx, %rax
    imulq  %rcx, %rax
    addq   %r13, %rax
    movq   96(%rsp), %rcx
    addq   %rax, %rcx
    movsd  %xmm0, (%rcx)
    incq   %r13
    jmp    .LP3_j
.LP3_next_i:
    incq   %rbx
    jmp    .LP3_i
.LP3_end:

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size mm3, .-mm3
