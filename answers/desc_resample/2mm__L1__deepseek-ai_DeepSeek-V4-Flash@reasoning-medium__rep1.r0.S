    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save dimensions
    movq %rdi, %r12     # ni
    movq %rsi, %r13     # nj
    movq %rdx, %r14     # nk
    movq %rcx, %r15     # nl

    # Save pointers
    movq %r8, %rbx      # tmp
    movq %r9, %rbp      # A

    # Load B, C, D from stack (after pushing 6 regs, offsets shift by 48)
    movq 56(%rsp), %rsi # B
    movq 64(%rsp), %rdi # C
    movq 72(%rsp), %rdx # D

    # Save alpha and beta
    vmovsd %xmm0, %xmm8 # alpha
    vmovsd %xmm1, %xmm9 # beta

    # ------------------------------------------------------------------
    # Part 1: tmp = alpha * A * B
    #   tmp[i][j] = alpha * sum_{k} A[i][k] * B[k][j]
    # ------------------------------------------------------------------
    movq $0, %r10       # i = 0
.L1_i:
    cmpq %r12, %r10
    jge .L1_done

    movq $0, %r11       # j = 0
.L1_j:
    cmpq %r13, %r11
    jge .L1_next_i

    # sum = 0
    vxorpd %xmm0, %xmm0, %xmm0

    movq $0, %r8        # k = 0
.L1_k:
    cmpq %r14, %r8
    jge .L1_store

    # a = A[i*nk + k]
    movq %r10, %rax
    imulq %r14, %rax
    addq %r8, %rax
    vmovsd (%rbp,%rax,8), %xmm1

    # b = B[k*nj + j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r11, %rax
    vmovsd (%rsi,%rax,8), %xmm2

    # sum += a * b
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0

    incq %r8
    jmp .L1_k

.L1_store:
    # sum *= alpha
    vmulsd %xmm8, %xmm0, %xmm0

    # tmp[i*nj + j] = sum
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    vmovsd %xmm0, (%rbx,%rax,8)

    incq %r11
    jmp .L1_j

.L1_next_i:
    incq %r10
    jmp .L1_i
.L1_done:

    # ------------------------------------------------------------------
    # Part 2: D = beta*D + tmp * C
    #   D[i][j] = beta*D[i][j] + sum_{k} tmp[i][k] * C[k][j]
    # ------------------------------------------------------------------
    movq $0, %r10       # i = 0
.L2_i:
    cmpq %r12, %r10
    jge .L2_done

    movq $0, %r11       # j = 0
.L2_j:
    cmpq %r15, %r11
    jge .L2_next_i

    # sum = 0
    vxorpd %xmm0, %xmm0, %xmm0

    movq $0, %r8        # k = 0
.L2_k:
    cmpq %r13, %r8
    jge .L2_update

    # t = tmp[i*nj + k]
    movq %r10, %rax
    imulq %r13, %rax
    addq %r8, %rax
    vmovsd (%rbx,%rax,8), %xmm1

    # c = C[k*nl + j]
    movq %r8, %rax
    imulq %r15, %rax
    addq %r11, %rax
    vmovsd (%rdi,%rax,8), %xmm2

    # sum += t * c
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0

    incq %r8
    jmp .L2_k

.L2_update:
    # load old D[i*nl + j]
    movq %r10, %rax
    imulq %r15, %rax
    addq %r11, %rax
    vmovsd (%rdx,%rax,8), %xmm1

    # beta * oldD
    vmulsd %xmm9, %xmm1, %xmm1

    # + sum
    vaddsd %xmm0, %xmm1, %xmm1

    # store back to D
    vmovsd %xmm1, (%rdx,%rax,8)

    incq %r11
    jmp .L2_j

.L2_next_i:
    incq %r10
    jmp .L2_i
.L2_done:

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx

    ret
.size mm2, .-mm2
