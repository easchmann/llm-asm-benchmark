.text
.global mm2
.type mm2, @function

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # Stack: [rsp+8] = tmp, [rsp+16] = A, [rsp+24] = B, [rsp+32] = C, [rsp+40] = D

    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r15      # ni
    movq    %rsi, %r14      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r12      # nl

    # Load alpha, beta
    movsd   %xmm0, %xmm13   # alpha
    movsd   %xmm1, %xmm14   # beta

    # Load stack arguments (rbp relative, after pushes rbp is at original rsp)
    # Stack layout at entry: ret, rbp, rbx, r12, r13, r14, r15 (7*8=56 bytes pushed)
    # Arguments start at rbp + 16 (ret + saved rbp)
    movq    16(%rbp), %r8   # tmp
    movq    24(%rbp), %r9   # A
    movq    32(%rbp), %r10  # B
    movq    40(%rbp), %r11  # C
    movq    48(%rbp), %rcx  # D

    # ============================================================
    # Step 1: tmp = alpha * A * B  (size ni x nj)
    # tmp[i*nj + j] = alpha * sum_k A[i*nk + k] * B[k*nj + j]
    # ============================================================
    xorq    %rax, %rax      # i = 0
.loop_i_1:
    cmpq    %r15, %rax
    jge     .step2_setup

    xorq    %rdi, %rdi      # j = 0
.loop_j_1:
    cmpq    %r14, %rdi
    jge     .next_i_1

    xorpd   %xmm0, %xmm0    # sum = 0
    xorq    %rsi, %rsi      # k = 0
.loop_k_1:
    cmpq    %r13, %rsi
    jge     .store_1

    # A[i*nk + k]
    movq    %rax, %rbx
    imulq   %r13, %rbx    # i * nk
    addq    %rsi, %rbx    # + k
    movsd   (%r9,%rbx,8), %xmm1

    # B[k*nj + j]
    movq    %rsi, %rbx
    imulq   %r14, %rbx    # k * nj
    addq    %rdi, %rbx    # + j
    movsd   (%r10,%rbx,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .loop_k_1

.store_1:
    mulsd   %xmm13, %xmm0     # * alpha
    # Store to tmp[i*nj + j]
    movq    %rax, %rbx
    imulq   %r14, %rbx    # i * nj
    addq    %rdi, %rbx    # + j
    movsd   %xmm0, (%r8,%rbx,8)

    incq    %rdi
    jmp     .loop_j_1

.next_i_1:
    incq    %rax
    jmp     .loop_i_1

    # ============================================================
    # Step 2: D = beta * D + tmp * C
    # D[i*nl + l] = beta * D[i*nl + l] + sum_j tmp[i*nj + j] * C[j*nl + l]
    # ============================================================
.step2_setup:
    # r8=tmp, r11=C, rcx=D (already loaded)
    # r15=ni, r14=nj, r12=nl
    xorq    %rax, %rax      # i
.loop_i_2:
    cmpq    %r15, %rax
    jge     .done

    xorq    %rdi, %rdi      # l
.loop_l_2:
    cmpq    %r12, %rdi
    jge     .next_i_2

    # Load beta * D[i*nl + l]
    movq    %rax, %rbx
    imulq   %r12, %rbx    # i * nl
    addq    %rdi, %rbx    # + l
    movsd   (%rcx,%rbx,8), %xmm0
    mulsd   %xmm14, %xmm0     # beta * D

    xorq    %rsi, %rsi      # j
.loop_j_2:
    cmpq    %r14, %rsi
    jge     .store_2

    # tmp[i*nj + j]
    movq    %rax, %rdx
    imulq   %r14, %rdx    # i * nj
    addq    %rsi, %rdx    # + j
    movsd   (%r8,%rdx,8), %xmm1

    # C[j*nl + l]
    movq    %rsi, %rdx
    imulq   %r12, %rdx    # j * nl
    addq    %rdi, %rdx    # + l
    movsd   (%r11,%rdx,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .loop_j_2

.store_2:
    movsd   %xmm0, (%rcx,%rbx,8)  # rbx still holds i*nl + l

    incq    %rdi
    jmp     .loop_l_2

.next_i_2:
    incq    %rax
    jmp     .loop_i_2

.done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
