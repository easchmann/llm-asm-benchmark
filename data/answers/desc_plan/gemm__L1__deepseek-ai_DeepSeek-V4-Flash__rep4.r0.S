    .text
    .globl gemm

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta in callee-saved xmm registers (xmm8-xmm15)
    movapd  %xmm0, %xmm8          # alpha
    movapd  %xmm1, %xmm9          # beta

    # Compute strides in bytes
    # stride_C = nj * 8, stride_A = nk * 8, stride_B = nj * 8
    movq    %rsi, %r10            # r10 = nj
    shlq    $3, %r10              # r10 = nj * 8 (stride for C and B rows)
    movq    %rdx, %r11            # r11 = nk
    shlq    $3, %r11              # r11 = nk * 8 (stride for A rows)

    # Outer loop over i (rows of C)
    xorq    %rbx, %rbx            # i = 0
.Li_loop:
    cmpq    %rdi, %rbx            # if i >= ni, done
    jge     .Ldone

    # Compute pointers for current row
    # r15 = C + i * nj * 8
    movq    %rcx, %r15            # r15 = C base
    movq    %rbx, %rax            # rax = i
    imulq   %r10, %rax            # rax = i * stride_C
    addq    %rax, %r15            # r15 = C + i*stride_C

    # r14 = A + i * nk * 8
    movq    %r8, %r14             # r14 = A base
    movq    %rbx, %rax            # rax = i
    imulq   %r11, %rax            # rax = i * stride_A
    addq    %rax, %r14            # r14 = A + i*stride_A

    # --- Beta scaling for this row of C ---
    # for j = 0 .. nj-1: C[i][j] *= beta
    movq    %rsi, %rdx            # use rdx as j counter (we saved nk elsewhere)
    xorq    %r12, %r12            # j = 0

    # Broadcast beta to ymm9 (upper part zeroed, but we use scalar for multiply)
    vbroadcastsd %xmm9, %ymm11    # ymm11 = beta replicated

.Lbeta_loop:
    cmpq    %rsi, %r12            # if j >= nj, done
    jge     .Lbeta_done

    # Process 4 doubles at a time if j+4 <= nj
    leaq    4(%r12), %rax
    cmpq    %rsi, %rax
    jg      .Lbeta_tail

    vmovupd (%r15,%r12,8), %ymm0  # load C[i][j..j+3]
    vmulpd  %ymm11, %ymm0, %ymm0  # multiply by beta
    vmovupd %ymm0, (%r15,%r12,8)  # store back
    addq    $4, %r12
    jmp     .Lbeta_loop

.Lbeta_tail:
    # Process remaining (less than 4) elements
    cmpq    %rsi, %r12
    jge     .Lbeta_done

    # Process 2 doubles if j+2 <= nj
    leaq    2(%r12), %rax
    cmpq    %rsi, %rax
    jg      .Lbeta_scalar

    movupd  (%r15,%r12,8), %xmm0
    mulpd   %xmm11, %xmm0         # scalar multiply (xmm11 low has beta)
    movupd  %xmm0, (%r15,%r12,8)
    addq    $2, %r12
    jmp     .Lbeta_tail

.Lbeta_scalar:
    # Process one element
    movsd   (%r15,%r12,8), %xmm0
    mulsd   %xmm9, %xmm0          # multiply by beta
    movsd   %xmm0, (%r15,%r12,8)
    incq    %r12
    jmp     .Lbeta_tail

.Lbeta_done:
    # --- Main k-loop: C[i][j] += alpha * A[i][k] * B[k][j] ---
    xorq    %r13, %r13            # k = 0

.Lk_loop:
    cmpq    %rdx, %r13            # if k >= nk, done (note rdx still has nk)
    jge     .Lnext_i

    # Load A[i][k] and multiply by alpha
    movsd   (%r14,%r13,8), %xmm0  # xmm0 = A[i][k]
    mulsd   %xmm8, %xmm0          # xmm0 = alpha * A[i][k]
    # Broadcast to ymm0 for vector use
    vbroadcastsd %xmm0, %ymm10    # ymm10 = alpha * A[i][k] replicated

    # Compute B_row = B + k * nj * 8
    movq    %r9, %rax             # rax = B base
    movq    %r13, %rcx            # rcx = k
    imulq   %r10, %rcx            # rcx = k * stride_B
    addq    %rcx, %rax            # rax = B + k*stride_B

    # Inner j-loop
    xorq    %r12, %r12            # j = 0

.Lj_loop:
    cmpq    %rsi, %r12            # if j >= nj, done
    jge     .Lnext_k

    # Process 4 columns at a time if j+4 <= nj
    leaq    4(%r12), %rcx
    cmpq    %rsi, %rcx
    jg      .Lj_tail

    vmovupd (%rax,%r12,8), %ymm0  # load B[k][j..j+3]
    vmulpd  %ymm10, %ymm0, %ymm0  # multiply by alpha*A[i][k]
    vmovupd (%r15,%r12,8), %ymm1  # load C[i][j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1   # add
    vmovupd %ymm1, (%r15,%r12,8)  # store back
    addq    $4, %r12
    jmp     .Lj_loop

.Lj_tail:
    # Handle remaining 2 or 1 elements
    cmpq    %rsi, %r12
    jge     .Lnext_k

    # Check if 2 elements fit
    leaq    2(%r12), %rcx
    cmpq    %rsi, %rcx
    jg      .Lj_scalar

    movupd  (%rax,%r12,8), %xmm0  # load 2 doubles from B
    mulpd   %xmm10, %xmm0         # multiply by alpha*A[i][k] (broadcast in low 64 bits)
    movupd  (%r15,%r12,8), %xmm1  # load 2 from C
    addpd   %xmm0, %xmm1
    movupd  %xmm1, (%r15,%r12,8)
    addq    $2, %r12
    jmp     .Lj_tail

.Lj_scalar:
    # One element
    movsd   (%rax,%r12,8), %xmm0
    mulsd   %xmm10, %xmm0         # multiply by alpha*A[i][k]
    addsd   (%r15,%r12,8), %xmm0  # add to C
    movsd   %xmm0, (%r15,%r12,8)
    incq    %r12
    jmp     .Lj_tail

.Lnext_k:
    incq    %r13
    jmp     .Lk_loop

.Lnext_i:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
