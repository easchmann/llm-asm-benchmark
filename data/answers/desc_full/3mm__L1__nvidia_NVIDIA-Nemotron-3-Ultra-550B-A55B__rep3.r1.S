.section .text
.globl mm3
.type mm3, @function
.align 16

.macro matmul_kernel suffix
    // Kernel registers:
    // RDI = M, RDX = K, RSI = N
    // RCX = A_ptr, R8 = B_ptr, R9 = C_ptr
    // Temporaries: RAX, RBX, R10, R11, R12, R13
    // Vector registers: YMM0, YMM1, YMM2, YMM3

    // i loop
    xor %rax, %rax
.L_i_loop_\suffix:
    cmp %rax, %rdi
    jge .L_i_loop_end_\suffix

    // base_C_i = C_ptr + i*N*8
    mov %rax, %r10
    imul %rsi, %r10
    shl $3, %r10
    add %r9, %r10

    // base_A_i = A_ptr + i*K*8
    mov %rax, %r11
    imul %rdx, %r11
    shl $3, %r11
    add %rcx, %r11

    // Zero row i of C
    vxorpd %ymm1, %ymm1, %ymm1
    mov %rsi, %r9          // N
    shr $2, %r9            // vector count
    xor %r13, %r13         // element index
    test %r9, %r9
    jz .L_zero_scalar_\suffix
.L_zero_vec_\suffix:
    vmovupd %ymm1, (%r10, %r13, 8)
    add $4, %r13
    dec %r9
    jnz .L_zero_vec_\suffix
.L_zero_scalar_\suffix:
    mov %rsi, %r9
    and $3, %r9            // remainder count
    test %r9, %r9
    jz .L_zero_done_\suffix
.L_zero_scalar_loop_\suffix:
    movq $0, (%r10, %r13, 8)
    inc %r13
    dec %r9
    jnz .L_zero_scalar_loop_\suffix
.L_zero_done_\suffix:

    // k loop
    xor %rbx, %rbx
.L_k_loop_\suffix:
    cmp %rbx, %rdx
    jge .L_k_loop_end_\suffix

    // Load a = A[base_A_i + k*8]
    movsd (%r11, %rbx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    // base_B_k = B_ptr + k*N*8
    mov %rbx, %r12
    imul %rsi, %r12
    shl $3, %r12
    add %r8, %r12

    // j loop vectorized
    mov %rsi, %r9          // N
    shr $2, %r9            // vector count
    xor %r13, %r13         // element index
    test %r9, %r9
    jz .L_j_scalar_\suffix
.L_j_vec_\suffix:
    vmovupd (%r10, %r13, 8), %ymm1
    vmovupd (%r12, %r13, 8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r10, %r13, 8)
    add $4, %r13
    dec %r9
    jnz .L_j_vec_\suffix

.L_j_scalar_\suffix:
    mov %rsi, %r9
    and $3, %r9            // remainder count
    test %r9, %r9
    jz .L_j_done_\suffix
.L_j_scalar_loop_\suffix:
    movsd (%r10, %r13, 8), %xmm1
    movsd (%r12, %r13, 8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r10, %r13, 8)
    inc %r13
    dec %r9
    jnz .L_j_scalar_loop_\suffix
.L_j_done_\suffix:

    inc %rbx
    jmp .L_k_loop_\suffix

.L_k_loop_end_\suffix:

    inc %rax
    jmp .L_i_loop_\suffix

.L_i_loop_end_\suffix:
.endm

mm3:
    // Prologue: save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Save nl (RCX) and nm (R8) into callee-saved registers
    mov %rcx, %r14   // nl
    mov %r8, %r15    // nm

    // First multiplication: E = A * B
    // M = ni (RDI), K = nk (RDX), N = nj (RSI)
    // A_ptr = 16(%rbp), B_ptr = 24(%rbp), C_ptr = E (R9)
    mov 16(%rbp), %rcx   // A
    mov 24(%rbp), %r8    // B
    // RDI, RDX, RSI, R9 already set
    matmul_kernel 1

    // Save ni, nj, E_ptr for later use
    push %rdi   // ni
    push %rsi   // nj
    push %r9    // E_ptr

    // Second multiplication: F = C * D
    // M = nj (RSI), K = nm (R15), N = nl (R14)
    // A_ptr = C (40(%rbp)), B_ptr = D (48(%rbp)), C_ptr = F (32(%rbp))
    mov %rsi, %rdi       // M = nj
    mov %r15, %rdx       // K = nm
    mov %r14, %rsi       // N = nl
    mov 40(%rbp), %rcx   // C
    mov 48(%rbp), %r8    // D
    mov 32(%rbp), %r9    // F
    matmul_kernel 2

    // Restore ni, nj, E_ptr
    pop %r10   // E_ptr
    pop %rsi   // nj
    pop %rdi   // ni

    // Third multiplication: G = E * F
    // M = ni (RDI), K = nj (RSI), N = nl (R14)
    // A_ptr = E (R10), B_ptr = F (32(%rbp)), C_ptr = G (56(%rbp))
    mov %rsi, %rdx       // K = nj
    mov %r14, %rsi       // N = nl
    mov %r10, %rcx       // E
    mov 32(%rbp), %r8    // F
    mov 56(%rbp), %r9    // G
    matmul_kernel 3

    // Clean up upper YMM state
    vzeroupper

    // Epilogue: restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
