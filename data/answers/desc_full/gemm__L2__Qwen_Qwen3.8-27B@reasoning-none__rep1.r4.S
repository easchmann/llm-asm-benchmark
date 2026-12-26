    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   arg0 (%rdi):  ni
#   arg1 (%rsi):  nj
#   arg2 (%rdx):  nk
#   arg3 (%xmm0): alpha
#   arg4 (%xmm1): beta
#   arg5 (%rcx):  C pointer
#   arg6 (%r8):   A pointer
#   arg7 (%r9):   B pointer
#
# C = alpha * A * B + beta * C
# A is ni x nk row-major
# B is nk x nj row-major
# C is ni x nj row-major

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r11
    push    %r10
    sub     $32, %rsp

    # Save arguments:
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %xmm0 = alpha, %xmm1 = beta
    # %rcx = C, %r8 = A, %r9 = B

    # Save pointers and sizes
    mov     %rdi, %r12            # r12 = ni
    mov     %rsi, %r13            # r13 = nj
    mov     %rdx, %r14            # r14 = nk
    mov     %rcx, %r15            # r15 = C
    mov     %r8, %rbx             # rbx = A
    mov     %r9, %r11             # r11 = B

    # Save alpha and beta on stack
    movsd   %xmm0, -8(%rbp)       # save alpha
    movsd   %xmm1, -16(%rbp)      # save beta

    # Outer loop: i = 0 to ni-1
    xor     %eax, %eax            # i = 0

    # Check if ni <= 0
    cmpq    $0, %r12
    jle     .L_gemm_done

.L_gemm_outer:
    # Middle loop: j = 0 to nj-1
    xor     %esi, %esi            # j = 0

    # Check if nj <= 0
    cmpq    $0, %r13
    jle     .L_gemm_inc_i

.L_gemm_middle:
    # Compute base offset for row i in C: i * nj
    movq    %rax, %r10
    imulq   %r13, %r10            # r10 = i * nj

    # Compute &C[i*nj + j]
    leaq    (%r10, %rsi), %r10    # r10 = i*nj + j
    leaq    (%r15, %r10, 8), %r10 # r10 = &C[i*nj + j]

    # Compute base offset for row i in A: i * nk
    movq    %rax, %r9
    imulq   %r14, %r9             # r9 = i * nk

    # Initialize sum to 0
    xorps   %xmm2, %xmm2          # xmm2 = 0.0 (sum)

    # Inner loop: k = 0 to nk-1
    xor     %edx, %edx            # k = 0

    # Check if nk <= 0
    cmpq    $0, %r14
    jle     .L_gemm_after_inner

.L_gemm_inner:
    # Compute &A[i*nk + k]
    movq    %rdx, %r8             # r8 = k
    addq    %r9, %r8              # r8 = i*nk + k
    leaq    (%rbx, %r8, 8), %r8   # r8 = &A[i*nk + k]

    # Compute &B[k*nj + j]
    movq    %rdx, %r10            # r10 = k
    imulq   %r13, %r10            # r10 = k * nj
    addq    %rsi, %r10            # r10 = k*nj + j
    leaq    (%r11, %r10, 8), %r10 # r10 = &B[k*nj + j]

    # Load A[i*nk + k] and B[k*nj + j]
    movsd   (%r8), %xmm3          # xmm3 = A[i*nk + k]
    mulsd   (%r10), %xmm3         # xmm3 = A[i*nk + k] * B[k*nj + j]
    addsd   %xmm3, %xmm2          # xmm2 += product

    # Next k
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_gemm_inner

.L_gemm_after_inner:
    # Load alpha and beta
    movsd   -8(%rbp), %xmm0       # xmm0 = alpha
    movsd   -16(%rbp), %xmm1      # xmm1 = beta

    # Load old C[i*nj + j]
    movsd   (%r10), %xmm3         # xmm3 = old C value

    # alpha * sum
    mulsd   %xmm2, %xmm0          # xmm0 = alpha * sum

    # beta * old_C
    mulsd   %xmm3, %xmm1          # xmm1 = beta * old_C

    # alpha*sum + beta*old_C
    addsd   %xmm1, %xmm0          # xmm0 = result

    # Store result
    movsd   %xmm0, (%r10)

    # Next j
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_gemm_middle

.L_gemm_inc_i:
    # Next i
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_gemm_outer

.L_gemm_done:
    add     $32, %rsp
    pop     %r10
    pop     %r11
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
