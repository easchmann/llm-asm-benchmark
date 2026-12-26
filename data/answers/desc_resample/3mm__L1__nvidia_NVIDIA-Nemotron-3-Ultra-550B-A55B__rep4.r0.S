.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and set up stack frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp          # 128 bytes for local variables (16-byte aligned)

    # Store register arguments (first 6) into local slots
    movq    %rdi, 0(%rsp)       # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    movq    %r9,  40(%rsp)      # E

    # Load stack arguments (7th to 12th) from 16(%rbp) upwards
    movq    16(%rbp), %rax      # A
    movq    %rax, 48(%rsp)
    movq    24(%rbp), %rax      # B
    movq    %rax, 56(%rsp)
    movq    32(%rbp), %rax      # F
    movq    %rax, 64(%rsp)
    movq    40(%rbp), %rax      # C
    movq    %rax, 72(%rsp)
    movq    48(%rbp), %rax      # D
    movq    %rax, 80(%rsp)
    movq    56(%rbp), %rax      # G
    movq    %rax, 88(%rsp)

    # ============================================================
    # Kernel 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # ============================================================
    movq    0(%rsp),  %r10      # M = ni
    movq    8(%rsp),  %r11      # N = nj
    movq    16(%rsp), %r12      # K = nk
    movq    48(%rsp), %r13      # A_base
    movq    56(%rsp), %r14      # B_base
    movq    40(%rsp), %r15      # C_base = E

    # Precompute strides
    movq    %r12, %r9
    shlq    $3, %r9             # K8 = nk * 8
    movq    %r11, %r8
    shlq    $3, %r8             # N8 = nj * 8

    # Initialize row pointers
    movq    %r13, %rsi          # A_row = A_base
    movq    %r15, %rdi          # C_row = E_base
    xorq    %rbx, %rbx          # i = 0

.L_i_loop_1:
    cmpq    %r10, %rbx
    jge     .L_i_done_1

    # Vectorized j loop (step 4)
    xorq    %rbp, %rbp          # j = 0
.L_j_vec_loop_1:
    leaq    4(%rbp), %rax
    cmpq    %r11, %rax
    ja      .L_j_scalar_loop_1  # not enough columns for a full vector

    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0
    movq    %rsi, %rax          # A_ptr = A_row
    leaq    (%r14,%rbp,8), %rcx # B_ptr = B_base + j*8
    xorq    %rdx, %rdx          # k = 0
.L_k_loop_vec_1:
    cmpq    %r12, %rdx
    jge     .L_k_done_vec_1
    vbroadcastsd (%rax), %ymm1          # broadcast A[i,k]
    vmulpd       (%rcx), %ymm1, %ymm2   # multiply with B[k, j:j+3]
    vaddpd       %ymm2, %ymm0, %ymm0    # accumulate
    addq    $8, %rax
    addq    %r8, %rcx
    incq    %rdx
    jmp     .L_k_loop_vec_1
.L_k_done_vec_1:
    vmovupd %ymm0, (%rdi,%rbp,8)        # store to E[i, j:j+3]
    addq    $4, %rbp
    jmp     .L_j_vec_loop_1

.L_j_scalar_loop_1:
    cmpq    %r11, %rbp
    jge     .L_i_next_1

    xorpd   %xmm0, %xmm0                # scalar acc = 0
    movq    %rsi, %rax                  # A_ptr = A_row
    leaq    (%r14,%rbp,8), %rcx         # B_ptr = B_base + j*8
    xorq    %rdx, %rdx                  # k = 0
.L_k_loop_scalar_1:
    cmpq    %r12, %rdx
    jge     .L_k_done_scalar_1
    movsd   (%rax), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    %r8, %rcx
    incq    %rdx
    jmp     .L_k_loop_scalar_1
.L_k_done_scalar_1:
    movsd   %xmm0, (%rdi,%rbp,8)        # store to E[i, j]
    incq    %rbp
    jmp     .L_j_scalar_loop_1

.L_i_next_1:
    addq    %r9, %rsi                   # A_row += nk*8
    addq    %r8, %rdi                   # C_row += nj*8
    incq    %rbx
    jmp     .L_i_loop_1
.L_i_done_1:

    # ============================================================
    # Kernel 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # ============================================================
    movq    8(%rsp),  %r10      # M = nj
    movq    24(%rsp), %r11      # N = nl
    movq    32(%rsp), %r12      # K = nm
    movq    72(%rsp), %r13      # A_base = C
    movq    80(%rsp), %r14      # B_base = D
    movq    64(%rsp), %r15      # C_base = F

    movq    %r12, %r9
    shlq    $3, %r9             # K8 = nm * 8
    movq    %r11, %r8
    shlq    $3, %r8             # N8 = nl * 8

    movq    %r13, %rsi          # A_row = C_base
    movq    %r15, %rdi          # C_row = F_base
    xorq    %rbx, %rbx          # i = 0

.L_i_loop_2:
    cmpq    %r10, %rbx
    jge     .L_i_done_2

    xorq    %rbp, %rbp          # j = 0
.L_j_vec_loop_2:
    leaq    4(%rbp), %rax
    cmpq    %r11, %rax
    ja      .L_j_scalar_loop_2

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    leaq    (%r14,%rbp,8), %rcx
    xorq    %rdx, %rdx
.L_k_loop_vec_2:
    cmpq    %r12, %rdx
    jge     .L_k_done_vec_2
    vbroadcastsd (%rax), %ymm1
    vmulpd       (%rcx), %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r8, %rcx
    incq    %rdx
    jmp     .L_k_loop_vec_2
.L_k_done_vec_2:
    vmovupd %ymm0, (%rdi,%rbp,8)
    addq    $4, %rbp
    jmp     .L_j_vec_loop_2

.L_j_scalar_loop_2:
    cmpq    %r11, %rbp
    jge     .L_i_next_2

    xorpd   %xmm0, %xmm0
    movq    %rsi, %rax
    leaq    (%r14,%rbp,8), %rcx
    xorq    %rdx, %rdx
.L_k_loop_scalar_2:
    cmpq    %r12, %rdx
    jge     .L_k_done_scalar_2
    movsd   (%rax), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    %r8, %rcx
    incq    %rdx
    jmp     .L_k_loop_scalar_2
.L_k_done_scalar_2:
    movsd   %xmm0, (%rdi,%rbp,8)
    incq    %rbp
    jmp     .L_j_scalar_loop_2

.L_i_next_2:
    addq    %r9, %rsi
    addq    %r8, %rdi
    incq    %rbx
    jmp     .L_i_loop_2
.L_i_done_2:

    # ============================================================
    # Kernel 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # ============================================================
    movq    0(%rsp),  %r10      # M = ni
    movq    24(%rsp), %r11      # N = nl
    movq    8(%rsp),  %r12      # K = nj
    movq    40(%rsp), %r13      # A_base = E
    movq    64(%rsp), %r14      # B_base = F
    movq    88(%rsp), %r15      # C_base = G

    movq    %r12, %r9
    shlq    $3, %r9             # K8 = nj * 8
    movq    %r11, %r8
    shlq    $3, %r8             # N8 = nl * 8

    movq    %r13, %rsi          # A_row = E_base
    movq    %r15, %rdi          # C_row = G_base
    xorq    %rbx, %rbx          # i = 0

.L_i_loop_3:
    cmpq    %r10, %rbx
    jge     .L_i_done_3

    xorq    %rbp, %rbp          # j = 0
.L_j_vec_loop_3:
    leaq    4(%rbp), %rax
    cmpq    %r11, %rax
    ja      .L_j_scalar_loop_3

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rax
    leaq    (%r14,%rbp,8), %rcx
    xorq    %rdx, %rdx
.L_k_loop_vec_3:
    cmpq    %r12, %rdx
    jge     .L_k_done_vec_3
    vbroadcastsd (%rax), %ymm1
    vmulpd       (%rcx), %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r8, %rcx
    incq    %rdx
    jmp     .L_k_loop_vec_3
.L_k_done_vec_3:
    vmovupd %ymm0, (%rdi,%rbp,8)
    addq    $4, %rbp
    jmp     .L_j_vec_loop_3

.L_j_scalar_loop_3:
    cmpq    %r11, %rbp
    jge     .L_i_next_3

    xorpd   %xmm0, %xmm0
    movq    %rsi, %rax
    leaq    (%r14,%rbp,8), %rcx
    xorq    %rdx, %rdx
.L_k_loop_scalar_3:
    cmpq    %r12, %rdx
    jge     .L_k_done_scalar_3
    movsd   (%rax), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    %r8, %rcx
    incq    %rdx
    jmp     .L_k_loop_scalar_3
.L_k_done_scalar_3:
    movsd   %xmm0, (%rdi,%rbp,8)
    incq    %rbp
    jmp     .L_j_scalar_loop_3

.L_i_next_3:
    addq    %r9, %rsi
    addq    %r8, %rdi
    incq    %rbx
    jmp     .L_i_loop_3
.L_i_done_3:

    # Epilogue: restore stack and registers
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
