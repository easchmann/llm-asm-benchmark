# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V ABI argument mapping:
#   Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9, R10, R11, [RSP+8], ...
#   Floating-point args:  XMM0, XMM1, XMM2, ...
#
#   %rdi  = ni
#   %rsi  = nj
#   %rdx  = nk
#   %rcx  = nl
#   %xmm0 = alpha
#   %xmm1 = beta
#   %r8   = tmp
#   %r9   = A
#   %r10  = B
#   %r11  = C
#   [rsp+8] = D

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    # Save D from stack
    mov     8(%rsp), %r12

    # Save arguments to callee-saved registers
    mov     %rdi, %r13        # r13 = ni
    mov     %rsi, %r14        # r14 = nj
    mov     %rdx, %r15        # r15 = nk
    mov     %rcx, %rbx        # rbx = nl
    mov     %r8,  %rbp        # rbp = tmp

    # Save alpha and beta to callee-saved XMM registers
    movsd   %xmm0, %xmm6      # xmm6 = alpha
    movsd   %xmm1, %xmm7      # xmm7 = beta

    # Set up stack frame and save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save A, B, C pointers on stack
    # After pushes, rsp points to saved r15
    # We'll allocate 24 bytes for A, B, C
    sub     $24, %rsp
    mov     %r9,  (%rsp)      # A
    mov     %r10, 8(%rsp)     # B
    mov     %r11, 16(%rsp)    # C

    # =====================================================================
    # Step 1: Compute tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # =====================================================================

    # i loop
    xor     %rdi, %rdi
.L1_i_loop:
    cmp     %r13, %rdi
    jge     .L1_done
    # i = rdi, row offset in A: i*nk, in tmp: i*nj

    # j loop
    xor     %rsi, %rsi
.L1_j_loop:
    cmp     %r14, %rsi
    jge     .L1_i_next

    # acc = 0.0
    xorpd   %xmm0, %xmm0

    # k loop
    xor     %rdx, %rdx
.L1_k_loop:
    cmp     %r15, %rdx
    jge     .L1_k_done

    # Load A[i*nk + k]
    # A pointer at (%rsp)
    mov     (%rsp), %rax
    # Compute i*nk + k
    mov     %rdi, %rcx
    mov     %r15, %r8
    imul    %r8, %rcx         # rcx = i * nk
    add     %rdx, %rcx        # rcx = i*nk + k
    movsd   (%rax, %rcx, 8), %xmm1

    # Load B[k*nj + j]
    # B pointer at 8(%rsp)
    mov     8(%rsp), %rax
    # Compute k*nj + j
    mov     %rdx, %rcx
    mov     %r14, %r8
    imul    %r8, %rcx         # rcx = k * nj
    add     %rsi, %rcx        # rcx = k*nj + j
    movsd   (%rax, %rcx, 8), %xmm2

    # acc += A[i][k] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rdx
    jmp     .L1_k_loop
.L1_k_done:

    # tmp[i*nj + j] = alpha * acc
    mulsd   %xmm6, %xmm0

    # Compute i*nj + j
    mov     %rdi, %rcx
    mov     %r14, %r8
    imul    %r8, %rcx         # rcx = i * nj
    add     %rsi, %rcx        # rcx = i*nj + j
    mov     %rbp, %rax
    movsd   %xmm0, (%rax, %rcx, 8)

    inc     %rsi
    jmp     .L1_j_loop
.L1_i_next:
    inc     %rdi
    jmp     .L1_i_loop
.L1_done:

    # =====================================================================
    # Step 2: Compute D = beta * D + tmp * C
    # D[i][l] = beta * D[i][l] + sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # =====================================================================

    # i loop
    xor     %rdi, %rdi
.L2_i_loop:
    cmp     %r13, %rdi
    jge     .L2_done
    # i = rdi

    # l loop
    xor     %rsi, %rsi
.L2_l_loop:
    cmp     %rbx, %rsi
    jge     .L2_i_next

    # acc = 0.0
    xorpd   %xmm0, %xmm0

    # j loop
    xor     %rdx, %rdx
.L2_j_loop:
    cmp     %r14, %rdx
    jge     .L2_j_done

    # Load tmp[i*nj + j]
    # tmp pointer in rbp
    mov     %rdi, %rcx
    mov     %r14, %r8
    imul    %r8, %rcx         # rcx = i * nj
    add     %rdx, %rcx        # rcx = i*nj + j
    mov     %rbp, %rax
    movsd   (%rax, %rcx, 8), %xmm1

    # Load C[j*nl + l]
    # C pointer at 16(%rsp)
    mov     16(%rsp), %rax
    # Compute j*nl + l
    mov     %rdx, %rcx
    mov     %rbx, %r8
    imul    %r8, %rcx         # rcx = j * nl
    add     %rsi, %rcx        # rcx = j*nl + l
    movsd   (%rax, %rcx, 8), %xmm2

    # acc += tmp[i][j] * C[j][l]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rdx
    jmp     .L2_j_loop
.L2_j_done:

    # D[i*nl + l] = beta * D[i*nl + l] + acc
    # Load D[i*nl + l]
    # D pointer in r12
    mov     %rdi, %rcx
    mov     %rbx, %r8
    imul    %r8, %rcx         # rcx = i * nl
    add     %rsi, %rcx        # rcx = i*nl + l
    mov     %r12, %rax
    movsd   (%rax, %rcx, 8), %xmm1

    # D[i*nl + l] = beta * D[i*nl + l] + acc
    mulsd   %xmm7, %xmm1
    addsd   %xmm0, %xmm1

    # Store back to D[i*nl + l]
    movsd   %xmm1, (%rax, %rcx, 8)

    inc     %rsi
    jmp     .L2_l_loop
.L2_i_next:
    inc     %rdi
    jmp     .L2_i_loop
.L2_done:

    # =====================================================================
    # Epilogue: restore stack and return
    # =====================================================================
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
