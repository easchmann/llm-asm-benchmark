    .file   "gemm.s"
    .globl  gemm
    .type   gemm, @function
    .align  16
    .text

    # void gemm(long ni, long nj, long nk, double alpha, double beta,
    #           double *C, const double *A, const double *B)
    #
    # System V x86-64 calling convention:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

gemm:
    endbr64

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # r12 = ni, r13 = nj, r14 = nk
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14

    # Save pointers to stack
    # rsp points to r9, rsp+8 = r10, ...
    # After pushes: [rsp] = r9, [rsp+8] = r10, [rsp+16] = r11,
    #               [rsp+24] = r15, [rsp+32] = r14, [rsp+40] = r13,
    #               [rsp+48] = r12, [rsp+56] = rbx
    # We'll use:
    #   0(%rsp)  = B pointer (r9 saved)
    #   8(%rsp)  = C pointer (we'll store)
    #   16(%rsp) = A pointer (we'll store)
    movq    %rcx, 8(%rsp)
    movq    %r8,  16(%rsp)

    # alpha in xmm0, beta in xmm1
    # Broadcast beta to ymm for vectorized scaling
    vbroadcastsd %xmm1, %ymm1

    # i = 0
    xorl    %edi, %edi

.Lrow_loop:
    cmpq    %r12, %rdi
    jge     .Ldone

    # --- Scale row i of C by beta ---
    # C pointer at 8(%rsp)
    movq    8(%rsp), %rsi
    # rax = i * nj
    movq    %rdi, %rax
    movq    %r13, %rdx
    mulq    %rdx
    leaq    (%rsi, %rax, 8), %rax   # rax = &C[i][0]

    # Vectorized scaling: process 4 doubles at a time
    movq    %r13, %rdx        # nj
    movq    %rdx, %rbx
    shrq    $2, %rbx          # rbx = nj / 4

    xorl    %ecx, %ecx        # ecx = block index
.Lscale_vec:
    cmpq    %rbx, %rcx
    jge     .Lscale_vec_done
    vmovupd (%rax, %rcx, 8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rcx, 8)
    incq    %rcx
    jmp     .Lscale_vec
.Lscale_vec_done:

    # Handle remainder
    movq    %r13, %rdx
    andl    $3, %edx
    leaq    (%rax, %rcx, 8), %rax
.Lscale_rem:
    testq   %rdx, %rdx
    jle     .Lscale_done
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rdx
    jmp     .Lscale_rem
.Lscale_done:

    # --- Accumulate for k ---
    # Precompute i*nk and i*nj
    movq    %rdi, %r10
    movq    %r14, %rdx
    mulq    %rdx              # r10 = i * nk
    movq    %r10, %r11        # save i*nk in r11

    movq    %rdi, %r15
    movq    %r13, %rdx
    mulq    %rdx              # r15 = i * nj

    # k = 0
    xorq    %rax, %rax

.Lk_loop:
    cmpq    %r14, %rax
    jge     .Lk_done

    # Load A[i][k]
    movq    16(%rsp), %rbx    # A pointer
    leaq    (%rbx, %r11, 8), %rbx
    leaq    (%rbx, %rax, 8), %rbx
    vmovsd  0(%rbx), %xmm2

    # factor = alpha * A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row base
    movq    8(%rsp), %rcx
    leaq    (%rcx, %r15, 8), %rcx   # rcx = &C[i][0]

    # B row base for row k: &B[k][0]
    movq    0(%rsp), %rbx     # B pointer
    movq    %rax, %rdx
    movq    %r13, %rsi
    mulq    %rsi              # rdx = k * nj
    leaq    (%rbx, %rdx, 8), %rdx   # rdx = &B[k][0]

    # Process 4 j's at a time
    movq    %r13, %rsi
    shrq    $2, %rsi          # rsi = nj/4

    xorl    %edi, %edi        # edi = j block index
.Linner_vec:
    cmpq    %rsi, %rdi
    jge     .Linner_vec_done
    vmovupd (%rdx, %rdi, 8), %ymm0    # ymm0 = B[k][j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0       # ymm0 = factor * B[k][j..j+3]
    vmovupd (%rcx, %rdi, 8), %ymm1    # ymm1 = C[i][j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1       # ymm1 = C + factor*B
    vmovupd %ymm1, (%rcx, %rdi, 8)
    incq    %rdi
    jmp     .Linner_vec
.Linner_vec_done:

    # Handle remainder j
    movq    %r13, %rsi
    andl    $3, %esi
    leaq    (%rcx, %rdi, 8), %rcx
    leaq    (%rdx, %rdi, 8), %rdx
.Linner_rem:
    testq   %rsi, %rsi
    jle     .Linner_done
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%rcx), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rsi
    jmp     .Linner_rem
.Linner_done:

    incq    %rax
    jmp     .Lk_loop
.Lk_done:

    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
