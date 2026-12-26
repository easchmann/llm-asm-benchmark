.text
.global mm2
.type mm2, @function

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8  = alpha, r9  = beta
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

    # Load alpha, beta (xmm regs are caller-saved, but we keep them in xmm for computation)
    movsd   %xmm0, %xmm13   # alpha
    movsd   %xmm1, %xmm14   # beta

    # Load stack arguments
    movq    16(%rbp), %rdi  # tmp
    movq    24(%rbp), %rsi  # A
    movq    32(%rbp), %rbx  # B
    movq    40(%rbp), %rcx  # C
    movq    48(%rbp), %rdx  # D

    # ============================================================
    # Step 1: tmp = alpha * A * B  (size ni x nj)
    # tmp[i*nj + j] = alpha * sum_k A[i*nk + k] * B[k*nj + j]
    # ============================================================
    xorq    %rax, %rax      # i = 0
.loop_i_tmp:
    cmpq    %r15, %rax
    jge     .done_tmp_i

    xorq    %rdi, %rdi      # j = 0
.loop_j_tmp:
    cmpq    %r14, %rdi
    jge     .next_i_tmp

    # Initialize sum = 0
    xorpd   %xmm0, %xmm0

    xorq    %rsi, %rsi      # k = 0
.loop_k_tmp:
    cmpq    %r13, %rsi
    jge     .store_tmp

    # Load A[i*nk + k]
    movq    %rax, %r8
    imulq   %r13, %r8     # i * nk
    addq    %rsi, %r8     # + k
    movsd   (%rsi,%r8,8), %xmm1   # Wait: rsi is base of A? No, rsi was tmp. Let's fix registers.

    # Registers mess. Let's re-assign fixed registers for Step 1.
    # r15=ni, r14=nj, r13=nk, r12=nl
    # rdi=tmp, rsi=A, rbx=B, rcx=C, rdx=D
    # Use rax=i, rdi=j, rsi=k, r8=temp index

    # Restart Step 1 with clear registers.
    jmp .step1_setup

.step1_setup:
    movq    16(%rbp), %r8   # tmp base -> r8
    movq    24(%rbp), %r9   # A base -> r9
    movq    32(%rbp), %r10  # B base -> r10
    # r15=ni, r14=nj, r13=nk
    xorq    %rax, %rax      # i
.loop_i_1:
    cmpq    %r15, %rax
    jge     .step2_setup

    xorq    %rdi, %rdi      # j
.loop_j_1:
    cmpq    %r14, %rdi
    jge     .next_i_1

    xorpd   %xmm0, %xmm0    # sum = 0
    xorq    %rsi, %rsi      # k
.loop_k_1:
    cmpq    %r13, %rsi
    jge     .store_1

    # A[i*nk + k]
    movq    %rax, %r11
    imulq   %r13, %r11    # i * nk
    addq    %rsi, %r11    # + k
    movsd   (%r9,%r11,8), %xmm1

    # B[k*nj + j]
    movq    %rsi, %r11
    imulq   %r14, %r11    # k * nj
    addq    %rdi, %r11    # + j
    movsd   (%r10,%r11,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .loop_k_1

.store_1:
    mulsd   %xmm13, %xmm0     # * alpha
    # Store to tmp[i*nj + j]
    movq    %rax, %r11
    imulq   %r14, %r11    # i * nj
    addq    %rdi, %r11    # + j
    movsd   %xmm0, (%r8,%r11,8)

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
    movq    16(%rbp), %r8   # tmp base
    movq    40(%rbp), %r9   # C base
    movq    48(%rbp), %r10  # D base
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
    movq    %rax, %r11
    imulq   %r12, %r11    # i * nl
    addq    %rdi, %r11    # + l
    movsd   (%r10,%r11,8), %xmm0
    mulsd   %xmm14, %xmm0     # beta * D

    xorq    %rsi, %rsi      # j
.loop_j_2:
    cmpq    %r14, %rsi
    jge     .store_2

    # tmp[i*nj + j]
    movq    %rax, %r11
    imulq   %r14, %r11    # i * nj
    addq    %rsi, %r11    # + j
    movsd   (%r8,%r11,8), %xmm1

    # C[j*nl + l]
    movq    %rsi, %r11
    imulq   %r12, %r11    # j * nl
    addq    %rdi, %r11    # + l
    movsd   (%r9,%r11,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .loop_j_2

.store_2:
    movsd   %xmm0, (%r10,%r11,8)  # r11 still holds i*nl + l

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
