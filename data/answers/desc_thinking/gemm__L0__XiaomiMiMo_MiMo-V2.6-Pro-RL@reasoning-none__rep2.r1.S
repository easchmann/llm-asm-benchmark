    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Args: ni=%rdi, nj=%rsi, nk=%rdx, alpha=%xmm0, beta=%xmm1, C=%rcx, A=%r8, B=%r9
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp            # keep 16-byte alignment

    movq    %rdi, %r12           # ni
    movq    %rsi, %r13           # nj
    movq    %rdx, %r14           # nk
    movsd   %xmm0, -56(%rbp)     # alpha
    movsd   %xmm1, -64(%rbp)     # beta
    movq    %rcx, -72(%rbp)      # C
    movq    %r8,  -80(%rbp)      # A
    movq    %r9,  -88(%rbp)      # B

    # broadcast alpha and beta
    movddup %xmm0, %xmm8         # xmm8 = [alpha, alpha]
    movddup %xmm1, %xmm9         # xmm9 = [beta,  beta]

    # load 1.0 for comparison
    movsd   .L_one(%rip), %xmm10

    xorq    %rbx, %rbx           # i = 0

.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_done_i

    # ptr_c = &C[i*nj]  (row of C)
    movq    %rbx, %r15
    imulq   %r13, %r15
    leaq    (%rcx, %r15, 8), %r15   # r15 = &C[i*nj]

    # ---- beta scaling ----
    ucomisd %xmm10, %xmm9
    je      .L_skip_beta

    # scalar beta != 1.0
    xorq    %rax, %rax
    movq    %r13, %rdx
.L_beta_scalar:
    cmpq    %rdx, %rax
    jge     .L_skip_beta
    movsd   (%r15, %rax, 8), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, (%r15, %rax, 8)
    incq    %rax
    jmp     .L_beta_scalar

.L_skip_beta:

    # ---- A_i = &A[i*nk] ----
    movq    %rbx, %r10
    imulq   %r14, %r10
    leaq    (%r8, %r10, 8), %r10    # r10 = &A[i*nk]

    xorq    %r11, %r11           # k = 0

.L_k_loop:
    cmpq    %r14, %r11
    jge     .L_done_k

    # ptr_b = &B[k*nj]  (row of B)
    movq    %r11, %r12
    imulq   %r13, %r12
    leaq    (%r9, %r12, 8), %r12   # r12 = &B[k*nj]

    # prod = alpha * A[i*nk+k]  (broadcast to both doubles)
    movsd   -56(%rbp), %xmm0        # alpha
    mulsd   (%r10, %r11, 8), %xmm0
    movddup %xmm0, %xmm7           # xmm7 = [prod, prod]
    movsd   %xmm0, -24(%rbp)       # save scalar prod

    # inner j loop (scalar, covers all j)
    xorq    %rax, %rax
    movq    %r13, %rdx

.L_j_loop:
    cmpq    %rdx, %rax
    jge     .L_done_j

    movsd   (%r12, %rax, 8), %xmm0
    mulsd   -24(%rbp), %xmm0
    addsd   (%r15, %rax, 8), %xmm0
    movsd   %xmm0, (%r15, %rax, 8)
    incq    %rax
    jmp     .L_j_loop

.L_done_j:
    incq    %r11
    jmp     .L_k_loop

.L_done_k:
    incq    %rbx
    jmp     .L_i_loop

.L_done_i:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.L_one:
    .double 1.0

    .text
    .size gemm, .-gemm
