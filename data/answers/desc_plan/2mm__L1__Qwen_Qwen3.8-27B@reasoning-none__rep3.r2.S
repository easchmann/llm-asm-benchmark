    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At entry (after pushes):
    # rsp+0:  saved rbx
    # rsp+8:  saved r12
    # rsp+16: saved r13
    # rsp+24: saved r14
    # rsp+32: saved r15
    # rsp+40: return address
    # rsp+48: tmp  (7th arg)
    # rsp+56: A    (8th arg)
    # rsp+64: B    (9th arg)
    # rsp+72: C    (10th arg)
    # rsp+80: D    (11th arg)

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # tmp, A, B, C, D on stack

    # Save dimensions
    movq    %rdi, %rax        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %r10        # nk
    movq    %rcx, %r11        # nl

    # Load pointers from stack
    movq    48(%rsp), %r12    # tmp
    movq    56(%rsp), %r13    # A
    movq    64(%rsp), %r14    # B
    movq    72(%rsp), %r15    # C
    # D is at 80(%rsp) - we'll use %rdx for D pointer later, or load when needed
    # Actually let's save D in a register too. We don't have more callee-saved.
    # We can use %rsi and %rdi as scratch. Let me reload D when needed from stack.

    # xmm0 = alpha, xmm1 = beta

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ni = rax, nj = rbx, nk = r10
    # tmp = r12, A = r13, B = r14
    testq   %rax, %rax
    jle     .Lphase1_done

    xorq    %rsi, %rsi        # i = 0

.Lp1_i:
    # row_a = A + i * nk * 8
    movq    %rsi, %r8
    imulq   %r10, %r8, %r8
    lea     (%r13, %r8, 8), %r8   # r8 = &A[i][0]

    # row_tmp = tmp + i * nj * 8
    movq    %rsi, %r9
    imulq   %rbx, %r9, %r9
    lea     (%r12, %r9, 8), %r9   # r9 = &tmp[i][0]

    xorq    %rdi, %rdi        # j = 0
    cmpq    %rbx, %rdi
    jge     .Lp1_next_i

.Lp1_j:
    # sum = 0
    xorps   %xmm2, %xmm2
    xorq    %rax, %rax        # k = 0
    cmpq    %r10, %rax
    jge     .Lp1_k_end

.Lp1_k:
    # Load A[i][k] = *(row_a + k*8)
    movsd   (%r8, %rax, 8), %xmm3

    # Load B[k][j] = *(B + (k*nj + j)*8)
    movq    %rax, %r11
    imulq   %rbx, %r11, %r11
    addq    %rdi, %r11
    movsd   (%r14, %r11, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rax
    cmpq    %r10, %rax
    jl      .Lp1_k

.Lp1_k_end:
    # tmp[i][j] = alpha * sum
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%r9, %rdi, 8)

    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .Lp1_j

.Lp1_next_i:
    incq    %rsi
    cmpq    %rax, %rsi
    jl      .Lp1_i

.Lphase1_done:

    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ni = rax, nj = rbx, nl = r11
    # tmp = r12, C = r15, D at 80(%rsp)
    testq   %rax, %rax
    jle     .Lphase2_done

    movq    80(%rsp), %rdx    # D pointer

    xorq    %rsi, %rsi        # i = 0

.Lp2_i:
    # row_tmp = tmp + i * nj * 8
    movq    %rsi, %r8
    imulq   %rbx, %r8, %r8
    lea     (%r12, %r8, 8), %r8   # r8 = &tmp[i][0]

    # row_d = D + i * nl * 8
    movq    %rsi, %r9
    imulq   %r11, %r9, %r9
    lea     (%rdx, %r9, 8), %r9   # r9 = &D[i][0]

    xorq    %rdi, %rdi        # j (column in D/C) = 0
    cmpq    %r11, %rdi
    jge     .Lp2_next_i

.Lp2_j:
    # sum = 0
    xorps   %xmm2, %xmm2
    xorq    %rax, %rax        # k = 0 (over nj)
    cmpq    %rbx, %rax
    jge     .Lp2_k_end

.Lp2_k:
    # Load tmp[i][k] = *(row_tmp + k*8)
    movsd   (%r8, %rax, 8), %xmm3

    # Load C[k][j] = *(C + (k*nl + j)*8)
    movq    %rax, %r14
    imulq   %r11, %r14, %r14
    addq    %rdi, %r14
    movsd   (%r15, %r14, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lp2_k

.Lp2_k_end:
    # D[i][j] = beta * D[i][j] + sum
    # Load current D[i][j]
    movsd   (%r9, %rdi, 8), %xmm3
    mulsd   %xmm1, %xmm3      # beta * D[i][j]
    addsd   %xmm2, %xmm3      # + sum
    movsd   %xmm3, (%r9, %rdi, 8)

    incq    %rdi
    cmpq    %r11, %rdi
    jl      .Lp2_j

.Lp2_next_i:
    incq    %rsi
    cmpq    %rax, %rsi
    jl      .Lp2_i

.Lphase2_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mm2, .-mm2
