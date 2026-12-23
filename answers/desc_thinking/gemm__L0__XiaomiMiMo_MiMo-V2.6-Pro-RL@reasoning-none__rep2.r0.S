    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Arguments: ni=%rdi, nj=%rsi, nk=%rdx, alpha=%xmm0, beta=%xmm1, C=%rcx, A=%r8, B=%r9
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          # Keep %rsp 16-byte aligned

    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movsd   %xmm0, -48(%rbp)   # alpha
    movsd   %xmm1, -56(%rbp)   # beta
    movq    %rcx, -64(%rbp)    # C
    movq    %r8,  -72(%rbp)    # A
    movq    %r9,  -80(%rbp)    # B

    xorq    %rbx, %rbx         # i = 0

.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_done_i

    # ptr_c = C + i*nj
    movq    %rbx, %r15
    imulq   %r13, %r15         # i*nj
    leaq    (%rcx, %r15, 8), %r15  # ptr_c = &C[i*nj]

    # beta scaling
    movsd   -56(%rbp), %xmm5   # beta
    movsd   .L_one(%rip), %xmm6
    ucomisd %xmm6, %xmm5
    je      .L_skip_beta

    # scalar beta != 1.0, scale full row
    xorq    %rax, %rax
    movq    %r13, %rdx
.L_beta_loop:
    cmpq    %rdx, %rax
    jge     .L_skip_beta
    movsd   (%r15, %rax, 8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%r15, %rax, 8)
    incq    %rax
    jmp     .L_beta_loop

.L_skip_beta:
    # vectorize if beta != 1.0 and nj >= 4
    movsd   -56(%rbp), %xmm5
    movsd   .L_one(%rip), %xmm6
    ucomisd %xmm6, %xmm5
    je      .L_start_k
    cmpq    $4, %r13
    jl      .L_start_k
    # vector beta scaling
    movddup %xmm5, %xmm5       # broadcast beta
    xorq    %rax, %rax
    movq    %r13, %rdx
    shrq    $2, %rdx
.L_beta_vec:
    cmpq    %rdx, %rax
    jge     .L_start_k
    movupd  (%r15, %rax, 4, 8), %xmm0
    movupd  16(%r15, %rax, 4, 8), %xmm1
    mulpd   %xmm5, %xmm0
    mulpd   %xmm5, %xmm1
    movupd  %xmm0, (%r15, %rax, 4, 8)
    movupd  %xmm1, 16(%r15, %rax, 4, 8)
    incq    %rax
    jmp     .L_beta_vec

.L_start_k:
    # A_i = &A[i*nk]
    movq    %rbx, %r10
    imulq   %r14, %r10
    leaq    (%r8, %r10, 8), %r10  # ptr_a = &A[i*nk]

    xorq    %r11, %r11         # k = 0

.L_k_loop:
    cmpq    %r14, %r11
    jge     .L_done_k

    # ptr_b = &B[k*nj]
    movq    %r11, %r12
    imulq   %r13, %r12
    leaq    (%r9, %r12, 8), %r12  # ptr_b = &B[k*nj]

    # prod = alpha * A[i*nk+k]
    movsd   -48(%rbp), %xmm0   # alpha
    mulsd   (%r10, %r11, 8), %xmm0  # alpha * A[i*nk+k]
    movsd   %xmm0, %xmm0       # ensure same reg
    movddup %xmm0, %xmm0       # broadcast prod
    movapd  %xmm0, %xmm7       # keep scalar prod in xmm7 low
    movsd   %xmm7, -88(%rbp)   # store prod for scalar path
    movaps  %xmm0, %xmm8       # broadcast prod (vector)

    # inner j loop
    xorq    %rax, %rax
    movq    %r13, %rdx

    # check if optimized: nj >= 4, 64-bit aligned pointers, can use FMA-less AVX
    cmpq    $4, %rdx
    jl      .L_j_scalar

    # unrolled/AVX2 path: use scalars first to align
.L_j_scalar:
    cmpq    %rdx, %rax
    jge     .L_done_j

    movsd   (%r12, %rax, 8), %xmm0   # B[k*nj+j]
    mulsd   -88(%rbp), %xmm0         # prod * B
    addsd   (%r15, %rax, 8), %xmm0   # C + product
    movsd   %xmm0, (%r15, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar

.L_done_j:
    incq    %r11
    jmp     .L_k_loop

.L_done_k:
    incq    %rbx
    movq    -64(%rbp), %rcx     # restore C
    jmp     .L_i_loop

.L_done_i:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.L_one:
    .double 1.0
    .text
    .size gemm, .-gemm
