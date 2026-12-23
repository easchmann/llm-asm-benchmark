    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)      rdi = n, rsi = A
#
# Cholesky-Crout (column by column), reads only the lower triangle.
#   for j in 0..n-1:
#       d = A[j][j] - sum_{k<j} A[j][k]^2
#       if d <= 0: return j+1
#       A[j][j] = sqrt(d)
#       for i in j+1..n-1:
#           A[i][j] = (A[i][j] - sum_{k<j} A[i][k]*A[j][k]) / A[j][j]
#
# Registers:
#   rdi n, rsi A, r8 j, r9 n*8, r10 &A[j*n], r11 i, rcx &A[i*n],
#   rdx k, rax scratch / &A[(i+1)*n], r12 vector loop limit,
#   xmm15 = 1/A[j][j]

cholesky:
    pushq   %r12
    movq    %rdi, %r9
    shlq    $3, %r9                 # row stride in bytes
    xorq    %r8, %r8                # j = 0
    movq    %rsi, %r10              # &A[0]

.Louter:
    cmpq    %rdi, %r8
    jge     .Lsuccess

    # ---- diagonal: d = A[j][j] - sum_{k<j} A[j][k]^2 ----
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    xorq    %rdx, %rdx
    movq    %r8, %r12
    andq    $-8, %r12               # unroll by 8 for the vector part
    testq   %r12, %r12
    jz      .Ldiag_v4

.Ldiag_vec8:
    vmovupd (%r10,%rdx,8), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm2
    vmovupd 32(%r10,%rdx,8), %ymm4
    vfmadd231pd %ymm4, %ymm4, %ymm3
    addq    $8, %rdx
    cmpq    %r12, %rdx
    jb      .Ldiag_vec8

.Ldiag_v4:
    movq    %r8, %r12
    andq    $-4, %r12
    cmpq    %r12, %rdx
    jae     .Ldiag_tail
.Ldiag_vec4:
    vmovupd (%r10,%rdx,8), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm2
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jb      .Ldiag_vec4

.Ldiag_tail:
    cmpq    %r8, %rdx
    jae     .Ldiag_reduce
.Ldiag_tail_loop:
    vmovsd  (%r10,%rdx,8), %xmm0
    vfmadd231sd %xmm0, %xmm0, %xmm1
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jb      .Ldiag_tail_loop

.Ldiag_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     # sum of squares

    vmovsd  (%r10,%r8,8), %xmm0     # A[j][j]
    vsubsd  %xmm1, %xmm0, %xmm0     # d
    vxorpd  %xmm4, %xmm4, %xmm4
    vucomisd %xmm4, %xmm0
    jbe     .Lfail                  # d <= 0 or NaN (PF -> CF -> jbe)
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r8,8)
    vmovsd  .Lone(%rip), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm15    # 1 / L[j][j]

    # ---- column entries below the diagonal, two rows at a time ----
    leaq    1(%r8), %r11            # i = j+1
    leaq    (%r10,%r9), %rcx        # &A[i*n]

.Lrow_pair_check:
    leaq    1(%r11), %rax
    cmpq    %rdi, %rax
    jge     .Lrow_single_check

    leaq    (%rcx,%r9), %rax        # &A[(i+1)*n]
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    xorq    %rdx, %rdx
    movq    %r8, %r12
    andq    $-4, %r12
    testq   %r12, %r12
    jz      .Lpair_tail

.Lpair_vec:
    vmovupd (%r10,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd (%rax,%rdx,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm3
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jb      .Lpair_vec

.Lpair_tail:
    cmpq    %r8, %rdx
    jae     .Lpair_reduce
.Lpair_tail_loop:
    vmovsd  (%r10,%rdx,8), %xmm0
    vmovsd  (%rcx,%rdx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm6
    vmovsd  (%rax,%rdx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm7
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jb      .Lpair_tail_loop

.Lpair_reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6

    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm0, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7

    vmovsd  (%rcx,%r8,8), %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    vmovsd  (%rax,%r8,8), %xmm0
    vsubsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r8,8)

    addq    $2, %r11
    leaq    (%rax,%r9), %rcx
    jmp     .Lrow_pair_check

.Lrow_single_check:
    cmpq    %rdi, %r11
    jge     .Lcol_done

    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm6, %xmm6, %xmm6
    xorq    %rdx, %rdx
    movq    %r8, %r12
    andq    $-4, %r12
    testq   %r12, %r12
    jz      .Lsing_tail

.Lsing_vec:
    vmovupd (%r10,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jb      .Lsing_vec

.Lsing_tail:
    cmpq    %r8, %rdx
    jae     .Lsing_reduce
.Lsing_tail_loop:
    vmovsd  (%r10,%rdx,8), %xmm0
    vmovsd  (%rcx,%rdx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm6
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jb      .Lsing_tail_loop

.Lsing_reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6

    vmovsd  (%rcx,%r8,8), %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

.Lcol_done:
    addq    $1, %r8
    addq    %r9, %r10
    jmp     .Louter

.Lsuccess:
    vzeroupper
    popq    %r12
    xorl    %eax, %eax
    ret

.Lfail:
    vzeroupper
    leaq    1(%r8), %rax
    popq    %r12
    ret

    .size cholesky, .-cholesky

    .section .rodata
    .align 8
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
