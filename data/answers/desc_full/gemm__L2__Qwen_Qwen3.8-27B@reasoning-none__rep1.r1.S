.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   arg0 (rdi):  ni
#   arg1 (rsi):  nj
#   arg2 (rdx):  nk
#   arg3 (rcx):  alpha (xmm0)
#   arg4 (r8):   beta  (xmm1)
#   arg5 (r9):   C pointer
#   arg6 (stack+8):  A pointer
#   arg7 (stack+16): B pointer
#
# C = alpha * A * B + beta * C
# A is ni x nk row-major
# B is nk x nj row-major
# C is ni x nj row-major

# We use a simple triple-nested loop:
# for i in 0..ni-1:
#   for j in 0..nj-1:
#     sum = 0.0
#     for k in 0..nk-1:
#       sum += A[i*nk+k] * B[k*nj+j]
#     C[i*nj+j] = alpha * sum + beta * C[i*nj+j]

# Use scalar double arithmetic with SSE2 for correctness.

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp          # space for alpha and beta (two doubles)

    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8 = A
    # %r9 = B

    mov     %rdi, %r12         # r12 = ni
    mov     %rsi, %r13         # r13 = nj
    mov     %rdx, %r14         # r14 = nk
    mov     %rcx, %rbx         # rbx = C
    mov     %r8,  %r15         # r15 = A

    # B pointer is in r9, which is caller-saved. We need to save it.
    # Let's use r11 for B (r11 is caller-saved, so we can use it freely)
    mov     %r9, %r11          # r11 = B

    # Save alpha and beta to stack
    movsd   %xmm0, -8(%rbp)   # save alpha
    movsd   %xmm1, -16(%rbp)  # save beta

    # Outer loop: i = 0 to ni-1
    xor     %eax, %eax         # i = 0
    cmpq    $0, %r12
    jle     .L_gemm_done

.L_gemm_outer:
    # Middle loop: j = 0 to nj-1
    xor     %edx, %edx         # j = 0
    cmpq    $0, %r13
    jle     .L_gemm_inc_i

.L_gemm_middle:
    # Compute C[i*nj + j]
    # C[i*nj + j] = C + (i*nj + j) * 8
    movq    %r13, %rcx
    mulq    %rax
    addq    %rdx, %rcx
    leaq    (%rbx,%rcx,8), %rcx   # rcx = &C[i*nj+j]

    # sum = 0
    xorps   %xmm2, %xmm2         # xmm2 = 0.0

    # Inner loop: k = 0 to nk-1
    xor     %esi, %esi           # k = 0
    cmpq    $0, %r14
    jle     .L_gemm_after_inner

.L_gemm_inner:
    # A[i*nk + k]
    # A[i*nk + k] = A + (i*nk + k) * 8
    movq    %r14, %rcx
    mulq    %rax
    addq    %rsi, %rcx
    leaq    (%r15,%rcx,8), %r8    # r8 = &A[i*nk+k]

    # B[k*nj + j]
    # B[k*nj + j] = B + (k*nj + j) * 8
    movq    %r13, %rcx
    mulq    %rsi
    addq    %rdx, %rcx
    leaq    (%r11,%rcx,8), %r9    # r9 = &B[k*nj+j]

    # sum += A[i*nk+k] * B[k*nj+j]
    movsd   (%r8), %xmm3
    movsd   (%r9), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rsi
    cmpq    %rsi, %r14
    jne     .L_gemm_inner

.L_gemm_after_inner:
    # C[i*nj+j] = alpha * sum + beta * C[i*nj+j]
    # Load alpha
    movsd   -8(%rbp), %xmm0       # xmm0 = alpha
    # Load beta
    movsd   -16(%rbp), %xmm1      # xmm1 = beta

    # Load old C[i*nj+j]
    movsd   (%rcx), %xmm3

    # alpha * sum
    mulsd   %xmm2, %xmm0          # xmm0 = alpha * sum

    # beta * old_C
    mulsd   %xmm3, %xmm1          # xmm1 = beta * old_C

    # alpha*sum + beta*old_C
    addsd   %xmm1, %xmm0          # xmm0 = alpha*sum + beta*old_C

    # Store result
    movsd   %xmm0, (%rcx)

    # Next j
    incq    %rdx
    cmpq    %rdx, %r13
    jne     .L_gemm_middle

.L_gemm_inc_i:
    # Next i
    incq    %rax
    cmpq    %rax, %r12
    jne     .L_gemm_outer

.L_gemm_done:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size gemm, .-gemm
