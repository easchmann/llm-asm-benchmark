.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# m in %rdi, n in %rsi, alpha in %xmm0, A in %rdx, B in %rcx
# A is m x m unit lower triangular (row-major), B is m x n (row-major)
# Computes B := alpha * (A^T * B)

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8         # m
    movq    %rsi, %r9         # n
    movq    %rdx, %r10        # A
    movq    %rcx, %r11        # B
    vmovsd  %xmm0, %xmm15     # alpha

    # Check if n == 0 (though spec says n >= 1)
    testq   %r9, %r9
    jle     .Lreturn

    # Broadcast alpha to ymm registers
    vbroadcastsd %xmm15, %ymm15

    # Process columns of B in chunks of 4
    xorq    %r12, %r12        # j = 0
.Lcol_loop:
    cmpq    %r9, %r12
    jge     .Lreturn

    # Calculate remaining columns
    movq    %r9, %r13
    subq    %r12, %r13        # rem = n - j
    cmpq    $4, %r13
    jl      .Lcol_tail

    # Process 4 columns at a time
    # Load column pointers
    leaq    (%r11,%r12,8), %r14       # B + j
    vmovapd (%r14), %ymm0             # load B[0:3, j]
    vmovapd 32(%r14), %ymm1
    vmovapd 64(%r14), %ymm2
    vmovapd 96(%r14), %ymm3

    # Initialize accumulators to zero
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    # Loop over k = 0 to m-1
    xorq    %rax, %rax        # k = 0
.Lk_loop_4:
    # Load A[k, 0..3] - row k of A, first 4 columns
    leaq    (%r10,%rax,8), %rbx
    leaq    (%rbx,%r8,8), %rbx        # A + k*m
    vmovapd (%rbx), %ymm8             # A[k, 0..3]

    # Broadcast A[k,0] to all lanes
    vperm2f128 $0x00, %ymm8, %ymm8, %ymm9
    vpermilpd $0x00, %ymm9, %ymm9
    vfmadd231pd %ymm0, %ymm9, %ymm4

    # Broadcast A[k,1]
    vperm2f128 $0x00, %ymm8, %ymm8, %ymm9
    vpermilpd $0x55, %ymm9, %ymm9
    vfmadd231pd %ymm1, %ymm9, %ymm5

    # Broadcast A[k,2]
    vperm2f128 $0x11, %ymm8, %ymm8, %ymm9
    vpermilpd $0x00, %ymm9, %ymm9
    vfmadd231pd %ymm2, %ymm9, %ymm6

    # Broadcast A[k,3]
    vperm2f128 $0x11, %ymm8, %ymm8, %ymm9
    vpermilpd $0x55, %ymm9, %ymm9
    vfmadd231pd %ymm3, %ymm9, %ymm7

    incq    %rax
    cmpq    %r8, %rax
    jl      .Lk_loop_4

    # Multiply by alpha and store
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7

    vmovapd %ymm4, (%r14)
    vmovapd %ymm5, 32(%r14)
    vmovapd %ymm6, 64(%r14)
    vmovapd %ymm7, 96(%r14)

    addq    $4, %r12
    jmp     .Lcol_loop

.Lcol_tail:
    # Process 1, 2, or 3 columns
    leaq    (%r11,%r12,8), %r14       # B + j

    # Load columns
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovsd  (%r14), %xmm0
    cmpq    $1, %r13
    je      .Ltail_1
    vmovsd  8(%r14), %xmm1
    cmpq    $2, %r13
    je      .Ltail_2
    vmovsd  16(%r14), %xmm2

.Ltail_2:
.Ltail_1:
    # Broadcast to ymm for vector operations
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    vbroadcastsd %xmm2, %ymm2

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6

    xorq    %rax, %rax
.Lk_loop_tail:
    leaq    (%r10,%rax,8), %rbx
    leaq    (%rbx,%r8,8), %rbx        # A + k*m

    # Load A[k,0], A[k,1], A[k,2]
    vmovsd  (%rbx), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vfmadd231pd %ymm0, %ymm7, %ymm4

    cmpq    $1, %r13
    je      .Lk_done_tail
    vmovsd  8(%rbx), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vfmadd231pd %ymm1, %ymm7, %ymm5

    cmpq    $2, %r13
    je      .Lk_done_tail
    vmovsd  16(%rbx), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vfmadd231pd %ymm2, %ymm7, %ymm6

.Lk_done_tail:
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lk_loop_tail

    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6

    vmovsd  %xmm4, (%r14)
    cmpq    $1, %r13
    je      .Lcol_done
    vmovsd  %xmm5, 8(%r14)
    cmpq    $2, %r13
    je      .Lcol_done
    vmovsd  %xmm6, 16(%r14)

.Lcol_done:
    addq    %r13, %r12
    jmp     .Lcol_loop

.Lreturn:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
