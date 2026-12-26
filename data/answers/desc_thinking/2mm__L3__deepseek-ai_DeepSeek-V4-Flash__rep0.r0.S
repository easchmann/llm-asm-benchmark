    .text
    .globl mm2
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, stack+16 = B, stack+24 = C, stack+32 = D

    # Save non-volatile registers and constants
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    # 1) Compute tmp = alpha * (A * B)   (dimension ni x nj)
    movq    %rdi, %r10          # r10 = ni
    imulq   %rsi, %r10          # r10 = ni*nj

    // Zero tmp first
    xorq    %r11, %r11
    xorpd   %xmm2, %xmm2
.zero_loop:
    cmp %r10, %r11
    jge .zero_done
    movsd   %xmm2, (%r8, %r11, 8)
    inc %r11
    jmp .zero_loop
.zero_done:

    // Compute A*B for each (i,j)
    xorq    %r12, %r12          # i = 0
.outer_i:
    cmp %rdi, %r12
    jge .done_AB
    xorq    %r13, %r13          # j = 0
.mid_j:
    cmp %rsi, %r13
    jge .next_i
    // Compute dot product for (i,j)
    xorpd   %xmm3, %xmm3       # sum = 0
    xorq    %r14, %r14          # k = 0
.inner_k:
    cmp %rdx, %r14
    jge .store_AB
    // load A[i*nk + k]
    movq    %r12, %rax
    imulq   %rdx, %rax
    addq    %r14, %rax
    movsd   (%r9, %rax, 8), %xmm4
    // load B[k*nj + j]
    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    movsd   (%r8, %rax, 8), %xmm5    // We'll need B, not tmp. But B is passed at stack offset 16.
    // Wait: B is at 0x10(%rbp) after prologue? Fix: B is at 8(%rbp) (after pushes)
    # Actually we have pushed 5 regs => 40 bytes, plus rbp = 8. So B is at 48(%rbp)
    movq    48(%rbp), %rax
    movq    %r14, %rcx
    imulq   %rsi, %rcx
    addq    %r13, %rcx
    movsd   (%rax, %rcx, 8), %xmm5
    // multiply and add
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    inc %r14
    jmp .inner_k
.store_AB:
    // tmp[i*nj + j] = alpha * sum
    mulsd   -8(%rbp), %xmm3
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    movsd   %xmm3, (%r8, %rax, 8)
    inc %r13
    jmp .mid_j
.next_i:
    inc %r12
    jmp .outer_i
.done_AB:

    // 2) Compute D = alpha*(A*B)*C + beta*D   (D is ni x nl)
    // First scale D by beta
    xorq    %r12, %r12          # i = 0
.scale_D_i:
    cmp %rdi, %r12
    jge .scale_D_done
    xorq    %r13, %r13          # j = 0
.scale_D_j:
    cmp %rcx, %r13
    jge .scale_D_next_i
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r13, %rax
    movq    32(%rbp), %rdx     # D pointer
    movsd   (%rdx, %rax, 8), %xmm4
    mulsd   -16(%rbp), %xmm4   # beta*D[i,j]
    movsd   %xmm4, (%rdx, %rax, 8)
    inc %r13
    jmp .scale_D_j
.scale_D_next_i:
    inc %r12
    jmp .scale_D_i
.scale_D_done:

    // Now add tmp*C
    xorq    %r12, %r12          # i = 0
.add_C_i:
    cmp %rdi, %r12
    jge .done_all
    xorq    %r13, %r13          # j = 0 (over nl)
.add_C_j:
    cmp %rcx, %r13
    jge .add_C_next_i
    // sum over k (nj) : tmp[i,nj]*C[k,j]
    xorpd   %xmm3, %xmm3
    xorq    %r14, %r14          # k = 0
.add_C_k:
    cmp %rsi, %r14
    jge .add_stored
    // tmp[i*nj + k]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r14, %rax
    movsd   (%r8, %rax, 8), %xmm4
    // C[k*nl + j]
    movq    24(%rbp), %rdx     # C pointer
    movq    %r14, %rax
    imulq   %rcx, %rax
    addq    %r13, %rax
    movsd   (%rdx, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    inc %r14
    jmp .add_C_k
.add_stored:
    // D[i*nl + j] += sum
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r13, %rax
    movq    32(%rbp), %rdx
    movsd   (%rdx, %rax, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdx, %rax, 8)
    inc %r13
    jmp .add_C_j
.add_C_next_i:
    inc %r12
    jmp .add_C_i
.done_all:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
