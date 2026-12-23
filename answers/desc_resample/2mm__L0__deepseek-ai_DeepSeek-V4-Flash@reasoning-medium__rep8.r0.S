.globl mm2
mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Load stack arguments: B, C, D
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Save C and D on our stack frame
    movq %r11, 16(%rsp)
    movq %r12, 24(%rsp)

    # Copy loop sizes into callee-saved registers
    movq %rdi, %r13   # ni
    movq %rsi, %r14   # nj
    movq %rdx, %r15   # nk
    movq %rcx, %rbx   # nl
    movq %rbx, 32(%rsp)   # save nl for later

    # Broadcast alpha and beta into ymm0, ymm1
    vbroadcastsd %xmm0, %ymm0   # alpha
    vbroadcastsd %xmm1, %ymm1   # beta

    # ==================== PART 1 : tmp = alpha * A * B ====================
    xorq %rdi, %rdi   # i = 0
.L1_i:
    cmpq %r13, %rdi
    jge .L1_end

    # A_row = A + i * nk
    movq %rdi, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movq %rax, %r12          # A_row base

    # tmp_row = tmp + i * nj
    movq %rdi, %rax
    imulq %r14, %rax
    addq %r8, %rax
    movq %rax, %r11          # tmp_row base

    # j = 0
    xorq %rsi, %rsi

    # limit = nj - 4
    movq %r14, %rax
    subq $4, %rax

    # --- vectorized j loop (4 columns at a time) ---
.L1_j_vec:
    cmpq %rsi, %rax
    jle .L1_j_vec_body       # if j <= nj-4, vector block
    jmp .L1_scalar

.L1_j_vec_body:
    # pA = A_row base (r12)
    movq %r12, %rdx
    # pB = B + j
    leaq (%r10, %rsi), %rcx
    # pTmp = tmp_row + j
    leaq (%r11, %rsi), %rbp

    # ymm2 = 0
    vxorpd %ymm2, %ymm2, %ymm2

    # k = 0
    xorq %rbx, %rbx
.L1_k_vec:
    cmpq %r15, %rbx
    jge .L1_k_vec_done

    # a = *pA, broadcast
    vbroadcastsd (%rdx), %ymm3
    vmovupd (%rcx), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    addq $8, %rdx          # pA += 1 double
    movq %r14, %rax
    shlq $3, %rax          # nj * 8
    addq %rax, %rcx        # pB += nj doubles
    incq %rbx
    jmp .L1_k_vec

.L1_k_vec_done:
    # tmp = alpha * sum
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)

    addq $4, %rsi
    jmp .L1_j_vec

    # --- scalar j remainder ---
.L1_scalar:
    cmpq %r14, %rsi
    jge .L1_i_end

.L1_scalar_body:
    # sum = 0
    vxorpd %xmm2, %xmm2, %xmm2
    # pA = A_row
    movq %r12, %rdx
    # pB = B + j
    leaq (%r10, %rsi), %rcx
    xorq %rbx, %rbx
.L1_k_scalar:
    cmpq %r15, %rbx
    jge .L1_k_scalar_done
    vmovsd (%rdx), %xmm3
    vmovsd (%rcx), %xmm4
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    addq $8, %rdx
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %rcx
    incq %rbx
    jmp .L1_k_scalar
.L1_k_scalar_done:
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r11, %rsi, 8)
    incq %rsi
    jmp .L1_scalar

.L1_i_end:
    incq %rdi
    jmp .L1_i

.L1_end:

    # ==================== PART 2 : D = beta*D + tmp*C ====================
    # restore C, D, nl
    movq 16(%rsp), %r11   # C
    movq 24(%rsp), %r12   # D
    movq 32(%rsp), %r15   # nl

    xorq %rdi, %rdi       # i = 0
.L2_i:
    cmpq %r13, %rdi
    jge .L2_end

    # D_row = D + i * nl
    movq %rdi, %rax
    imulq %r15, %rax
    addq %r12, %rax
    movq %rax, %rcx       # D_row

    # tmp_row = tmp + i * nj
    movq %rdi, %rax
    imulq %r14, %rax
    addq %r8, %rax
    movq %rax, %rdx       # tmp_row

    # l = 0
    xorq %rsi, %rsi

    # limit = nl - 4
    movq %r15, %rax
    subq $4, %rax

    # --- vectorized l loop (4 columns at a time) ---
.L2_l_vec:
    cmpq %rsi, %rax
    jle .L2_l_vec_body
    jmp .L2_scalar

.L2_l_vec_body:
    # pD = D_row + l
    leaq (%rcx, %rsi), %rbp
    # ymm2 = beta * D[pD]
    vmovupd (%rbp), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2

    # k = 0
    xorq %rbx, %rbx
    # pC = C + l
    leaq (%r11, %rsi), %r12

.L2_k_vec:
    cmpq %r14, %rbx
    jge .L2_k_vec_done

    # t = tmp_row[k], broadcast
    vmovsd (%rdx, %rbx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd (%r12), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    movq %r15, %rax
    shlq $3, %rax          # nl * 8
    addq %rax, %r12        # pC += nl doubles
    incq %rbx
    jmp .L2_k_vec

.L2_k_vec_done:
    vmovupd %ymm2, (%rbp)
    addq $4, %rsi
    jmp .L2_l_vec

    # --- scalar l remainder ---
.L2_scalar:
    cmpq %r15, %rsi
    jge .L2_i_end

.L2_scalar_body:
    # pD = D_row + l
    leaq (%rcx, %rsi), %r12
    vmovsd (%r12), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2   # beta * D

    # k = 0, pC = C + l
    xorq %rbx, %rbx
    leaq (%r11, %rsi), %rbp

.L2_k_scalar:
    cmpq %r14, %rbx
    jge .L2_k_scalar_done
    vmovsd (%rdx, %rbx, 8), %xmm3
    vmovsd (%rbp), %xmm4
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %rbp
    incq %rbx
    jmp .L2_k_scalar
.L2_k_scalar_done:
    vmovsd %xmm2, (%r12)
    incq %rsi
    jmp .L2_scalar

.L2_i_end:
    incq %rdi
    jmp .L2_i

.L2_end:

    # restore stack and callee-saved registers
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
