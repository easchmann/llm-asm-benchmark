    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments
    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %r9       # r9 = m
    movq    %rdx, %r10      # r10 = C
    movq    %rcx, %r11      # r11 = A
    movsd   %xmm0, -8(%rbp) # save alpha
    movsd   %xmm1, -16(%rbp) # save beta

    # Broadcast beta to ymm register
    vbroadcastsd -16(%rbp), %ymm14

    # Main loop over i
    xorq    %r12, %r12      # i = 0
.Li_loop:
    cmpq    %r8, %r12
    jge     .Lend_i_loop

    # Compute row offset for C: i*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n
    leaq    (%r10,%rax,8), %r13   # r13 = &C[i*n]

    # j = 0 to i — scale by beta (lower triangle)
    movq    %r12, %r14       # j = 0
    leaq    1(%r12), %r15    # upper bound j <= i => j+1 iterations
.Lbeta_loop:
    cmpq    %r15, %r14
    jge     .Lend_beta_loop
    
    # Process 4 elements at a time if possible
    movq    %r12, %rax
    subq    %r14, %rax       # remaining = i - j + 1
    cmpq    $4, %rax
    jl      .Lbeta_scalar

    # Vectorized beta scaling (4 doubles)
    vmovupd (%r13,%r14,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r14,8)
    addq    $4, %r14
    jmp     .Lbeta_loop

.Lbeta_scalar:
    movsd   (%r13,%r14,8), %xmm0
    mulsd   -16(%rbp), %xmm0
    movsd   %xmm0, (%r13,%r14,8)
    incq    %r14
    jmp     .Lbeta_loop

.Lend_beta_loop:

    # Main k loop for alpha * A[i][k] * A[j][k]
    xorq    %r15, %r15       # k = 0
.Lk_loop:
    cmpq    %r9, %r15
    jge     .Lend_k_loop

    # Load A[i][k]
    movq    %r12, %rax
    imulq   %r9, %rax        # i*m
    addq    %r15, %rax
    movsd   (%r11,%rax,8), %xmm0   # a_ik
    vbroadcastsd %xmm0, %ymm15    # broadcast A[i][k] to all lanes

    # j = 0 to i — inner j loop
    xorq    %r14, %r14       # j = 0
.Lj_loop:
    cmpq    %r12, %r14
    jg      .Lend_j_loop

    # Check if we can do vectorized (4 j's at once)
    movq    %r12, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .Lj_scalar

    # Vectorized: process 4 j's
    # Compute addresses
    leaq    (%r11,%r14,8), %rax
    leaq    (%r11,%r15,8), %rbx
    # A[j][k] = A[j*m + k] 
    # For vectorized: j, j+1, j+2, j+3
    movq    %r14, %rcx
    imulq   %r9, %rcx        # j*m
    addq    %r15, %rcx
    vmovupd (%r11,%rcx,8), %ymm0      # But this loads 4 contiguous from A? No, only A[j][k] index by index
    # We need to do scalar loads since A[j][k] is not contiguous for different j
    # So fallback to scalar approach for simplicity
    
.Lj_scalar:
    # Scalar j loop
    movq    %r14, %rax
    imulq   %r9, %rax        # j*m
    addq    %r15, %rax
    movsd   (%r11,%rax,8), %xmm0   # A[j][k]
    mulsd   -8(%rbp), %xmm0        # alpha * A[j][k]
    mulsd   %xmm15, %xmm0          # alpha * A[i][k] * A[j][k]
    
    # C[i*n + j] += result
    movsd   (%r13,%r14,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%r14,8)
    
    incq    %r14
    jmp     .Lj_loop

.Lend_j_loop:

    incq    %r15
    jmp     .Lk_loop

.Lend_k_loop:

    incq    %r12
    jmp     .Li_loop

.Lend_i_loop:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
