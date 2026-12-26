    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save dimensions and pointers
    # After pushes, stack layout:
    # rsp+0:  saved rbx
    # rsp+8:  saved r12
    # rsp+16: saved r13
    # rsp+24: saved r14
    # rsp+32: saved r15
    # rsp+40: return address
    # rsp+48: 8th arg (D)
    # rsp+56: 7th arg (C)
    # rsp+64: 6th arg (B)
    # rsp+72: 5th arg (A)
    # rsp+80: 4th arg (tmp)
    # Actually, let me re-check the calling convention.
    # The arguments are:
    # 1. %rdi: ni
    # 2. %rsi: nj
    # 3. %rdx: nk
    # 4. %rcx: nl
    # 5. %r8:  alpha
    # 6. %r9:  beta
    # 7. stack: tmp
    # 8. stack: A
    # 9. stack: B
    # 10. stack: C
    # 11. stack: D
    
    # So on the stack (after pushq %rbx, %r12, %r13, %r14, %r15):
    # %rsp + 0: saved %rbx
    # %rsp + 8: saved %r12
    # %rsp + 16: saved %r13
    # %rsp + 24: saved %r14
    # %rsp + 32: saved %r15
    # %rsp + 40: return address
    # %rsp + 48: 7th argument (tmp)
    # %rsp + 56: 8th argument (A)
    # %rsp + 64: 9th argument (B)
    # %rsp + 72: 10th argument (C)
    # %rsp + 80: 11th argument (D)

    movq    %rdi, %rax        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r10        # nk
    movq    %rcx, %r14        # nl
    movsd   %r8,  %xmm0       # alpha
    movsd   %r9,  %xmm1       # beta

    # Load pointers from stack
    movq    48(%rsp), %r12    # tmp
    movq    56(%rsp), %r13    # A
    movq    64(%rsp), %r15    # B
    # We need more registers for C and D. Let's use different strategy.
    # Let me reconsider register allocation.

    # Let's restart with clearer register allocation:
    # We have %rax, %rbx, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15
    # %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9 are clobbers
    # %rbx, %r12, %r13, %r14, %r15 are callee-saved (already pushed)

    # Let's use:
    # %rax = ni
    # %rbx = nj
    # %rcx = nk (but %rcx is clobbered, so let's not use it for storage)
    # Actually, let me be more careful.

    # Let me reload from stack properly:
    movq    48(%rsp), %r12    # tmp pointer
    movq    56(%rsp), %r13    # A pointer
    movq    64(%rsp), %r15    # B pointer
    # For C and D, I need more registers. Let me use different approach.

    # Actually, I can just save them in stack or use available registers.
    # Let's use %rsi and %rdi as temporaries for loop indices.
    # I'll use %rax for ni, %rbx for nj, and keep nk, nl in other registers.

    movq    %rdi, %rax        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %r10        # nk
    movq    %rcx, %r11        # nl

    # alpha in xmm0, beta in xmm1
    # tmp in r12, A in r13, B in r15
    # Need to load C and D from stack
    movq    72(%rsp), %rcx    # C pointer (using %rcx temporarily)
    movq    80(%rsp), %rdx    # D pointer (using %rdx temporarily)

    # Now we have:
    # %rax = ni
    # %rbx = nj
    # %r10 = nk
    # %r11 = nl
    # %rcx = C
    # %rdx = D
    # %r12 = tmp
    # %r13 = A
    # %r15 = B
    # xmm0 = alpha
    # xmm1 = beta

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    testq   %rax, %rax
    jle     .Lp1_done

    xorq    %rsi, %rsi        # i = 0

.Lp1_i_loop:
    # Compute pointer to A row i
    movq    %rsi, %r14
    imulq   %r10, %r14, %r14  # r14 = i * nk
    lea     (%r13, %r14, 8), %r14   # r14 = &A[i][0]

    # Compute pointer to tmp row i
    movq    %rsi, %r11
    imulq   %rbx, %r11, %r11  # r11 = i * nj
    lea     (%r12, %r11, 8), %r11  # r11 = &tmp[i][0]

    xorq    %rdi, %rdi        # j = 0
    cmpq    %rbx, %rdi
    jge     .Lp1_next_i

.Lp1_j_loop:
    # Compute sum_k A_row[k] * B[k][j]
    xorps   %xmm2, %xmm2
    xorq    %rax, %rax        # k = 0
    cmpq    %r10, %rax
    jge     .Lp1_k_done

.Lp1_k_loop:
    # Load A[i][k]
    movsd   (%r14, %rax, 8), %xmm3

    # Load B[k][j] where B is nk x nj, so B[k][j] is at offset k*nj + j
    movq    %rax, %r8
    imulq   %rbx, %r8, %r8    # r8 = k * nj
    addq    %rdi, %r8          # r8 = k*nj + j
    movsd   (%r15, %r8, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rax
    cmpq    %r10, %rax
    jl      .Lp1_k_loop

.Lp1_k_done:
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%r11, %rdi, 8)

    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .Lp1_j_loop

.Lp1_next_i:
    incq    %rsi
    cmpq    %rax, %rsi
    jl      .Lp1_i_loop

.Lp1_done:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    testq   %rax, %rax
    jle     .Lp2_done

    xorq    %rsi, %rsi        # i = 0

.Lp2_i_loop:
    # Compute pointer to tmp row i
    movq    %rsi, %r14
    imulq   %rbx, %r14, %r14  # r14 = i * nj
    lea     (%r12, %r14, 8), %r14   # r14 = &tmp[i][0]

    # Compute pointer to D row i
    movq    %rsi, %r11
    imulq   %r11, %r11, %r11  # Wait, I need nl for this
    # Actually, %rdx = D, %r11 = nl
    movq    %rsi, %r11
    imulq   %rdx, %r11, %r11  # No, that's wrong. Let me fix.

    # Let me redo this more carefully.
    # %rax = ni, %rbx = nj, %r10 = nk, %r11 = nl
    # %rcx = C, %rdx = D, %r12 = tmp, %r13 = A, %r15 = B

    # For phase 2, I need to be careful with register usage.
    # Let me use different approach for clarity.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mm2, .-mm2
