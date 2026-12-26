    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # Save alpha and beta
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # Load arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    # tmp in r8, A in r9
    # Load B, C, D from stack
    # After 6 pushes (48 bytes) + sub $32 (32 bytes) = 80 bytes added to rsp
    # Original stack args: 8(%rsp) B, 16(%rsp) C, 24(%rsp) D (at entry)
    # After pushes+sub, they are at rsp+88, rsp+96, rsp+104
    movq 88(%rsp), %rbx      # B
    movq 96(%rsp), %rbp      # C
    movq 104(%rsp), %r10     # D

    # ============ Phase 1: tmp = alpha * (A * B) ============
    xorq %r11, %r11          # i = 0
.L1_i:
    cmpq %r12, %r11
    jge .L1_done

    xorq %rsi, %rsi          # j = 0
.L1_j:
    cmpq %r13, %rsi
    jge .L1_j_next

    # acc = 0.0
    xorpd %xmm7, %xmm7

    xorq %rdi, %rdi          # k = 0
.L1_k:
    cmpq %r14, %rdi
    jge .L1_k_done

    # A[i*nk + k]
    movq %r11, %rax
    imulq %r14, %rax
    addq %rdi, %rax
    shlq $3, %rax
    movq %r9, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm0

    # B[k*nj + j]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %rbx, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1

    mulsd %xmm1, %xmm0       # A * B
    addsd %xmm0, %xmm7       # acc += ...

    incq %rdi
    jmp .L1_k

.L1_k_done:
    # tmp[i*nj + j] = alpha * acc
    movsd 0(%rsp), %xmm0     # alpha
    mulsd %xmm7, %xmm0
    movq %r11, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %r8, %rcx
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .L1_j

.L1_j_next:
    incq %r11
    jmp .L1_i

.L1_done:

    # ============ Phase 2: D = beta*D + tmp*C ============
    xorq %r11, %r11          # i = 0
.L2_i:
    cmpq %r12, %r11
    jge .L2_done

    xorq %rsi, %rsi          # j = 0
.L2_j:
    cmpq %r15, %rsi
    jge .L2_j_next

    # acc = 0.0
    xorpd %xmm7, %xmm7

    xorq %rdi, %rdi          # k = 0
.L2_k:
    cmpq %r13, %rdi
    jge .L2_k_done

    # tmp[i*nj + k]
    movq %r11, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    shlq $3, %rax
    movq %r8, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm0

    # C[k*nl + j]
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %rbp, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm7

    incq %rdi
    jmp .L2_k

.L2_k_done:
    # D[i*nl + j] = beta * D[i*nl + j] + acc
    movq %r11, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %r10, %rcx
    addq %rax, %rcx

    movsd (%rcx), %xmm0      # load D value
    movsd 8(%rsp), %xmm1     # beta
    mulsd %xmm1, %xmm0
    addsd %xmm7, %xmm0

    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .L2_j

.L2_j_next:
    incq %r11
    jmp .L2_i

.L2_done:

    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
