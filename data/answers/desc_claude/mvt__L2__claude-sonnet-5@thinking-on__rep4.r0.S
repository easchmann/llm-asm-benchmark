# mvt: x1 = x1 + A*y_1 ; x2 = x2 + A^T*y_2
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Args (SysV):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A
#
# A is row-major: A[i*n + j]

    .text
    .globl mvt
    .type mvt,@function
mvt:
    push    %rbx

    movq    %rdi, %rbx
    andq    $-4, %rbx          # rbx = n rounded down to multiple of 4

    # ----------------------------------------------------------------
    # Loop 1: for i in 0..n-1: x1[i] += dot(A[i,:], y_1)
    # ----------------------------------------------------------------
    xorq    %rax, %rax         # rax = i
    movq    %r9, %r10          # r10 = pointer to row i of A (starts at A)
L1_i:
    cmpq    %rdi, %rax
    jge     L1_done

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11         # r11 = j

L1_vec:
    cmpq    %rbx, %r11
    jge     L1_vecdone
    vmovupd (%r10,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     L1_vec
L1_vecdone:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = horizontal sum

L1_rem:
    cmpq    %rdi, %r11
    jge     L1_remdone
    vmovsd  (%r10,%r11,8), %xmm1
    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     L1_rem
L1_remdone:
    vmovsd  (%rsi,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    incq    %rax
    leaq    (%r10,%rdi,8), %r10     # advance row pointer by n doubles
    jmp     L1_i
L1_done:

    # ----------------------------------------------------------------
    # Loop 2: for j in 0..n-1: x2[i] += A[j,i]*y_2[j] for all i
    #          (equivalent to x2 += A^T * y_2)
    # ----------------------------------------------------------------
    xorq    %rax, %rax         # rax = j
    movq    %r9, %r10          # r10 = pointer to row j of A
L2_j:
    cmpq    %rdi, %rax
    jge     L2_done

    vmovsd  (%r8,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [s,s,s,s], xmm0 low = s

    xorq    %r11, %r11         # r11 = i

L2_vec:
    cmpq    %rbx, %r11
    jge     L2_vecdone
    vmovupd (%r10,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     L2_vec
L2_vecdone:

L2_rem:
    cmpq    %rdi, %r11
    jge     L2_remdone
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx,%r11,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)
    incq    %r11
    jmp     L2_rem
L2_remdone:

    incq    %rax
    leaq    (%r10,%rdi,8), %r10     # advance row pointer by n doubles
    jmp     L2_j
L2_done:

    pop     %rbx
    ret

    .size mvt, .-mvt
