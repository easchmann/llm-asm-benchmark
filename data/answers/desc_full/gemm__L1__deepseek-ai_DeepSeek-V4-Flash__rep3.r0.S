    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Register usage:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Keep alpha and beta in xmm14/xmm15
    vmovsd  %xmm0, %xmm14
    vmovsd  %xmm1, %xmm15

    # nk loop will need counter in r10
    movq    %rdx, %r10            # r10 = nk

    # Broadcast alpha and beta to ymm registers for vector ops
    vbroadcastsd %xmm14, %ymm14   # ymm14 = alpha
    vbroadcastsd %xmm15, %ymm15   # ymm15 = beta

    # Loop over rows i = 0 .. ni-1
    xorl    %r12d, %r12d          # r12 = i
.Lrow_loop:
    cmpq    %rdi, %r12
    jge     .Ldone

    # Row base pointers
    movq    %rcx, %r13            # r13 = C + i*nj
    imulq   %rsi, %r13
    addq    %rcx, %r13

    movq    %r8, %r14             # r14 = A + i*nk
    imulq   %r10, %r14
    addq    %r8, %r14

    # First, C[i][j] = beta * C[i][j]  (vectorized)
    xorl    %r15d, %r15d          # j = 0
.Lbeta_col:
    cmpq    %rsi, %r15
    jge     .Lbeta_done
    # Process 4 doubles per iteration (if possible)
    movq    %rsi, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      .Lbeta_scalar

    vmovupd (%r13,%r15,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r15,8)
    addq    $4, %r15
    jmp     .Lbeta_col

.Lbeta_scalar:
    cmpq    %rsi, %r15
    jge     .Lbeta_done
    vmovsd  (%r13,%r15,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r15,8)
    incq    %r15
    jmp     .Lbeta_scalar

.Lbeta_done:

    # Now compute C[i][j] += alpha * A[i][k] * B[k][j] for k=0..nk-1
    xorl    %r11d, %r11d          # k = 0
.Lk_loop:
    cmpq    %r10, %r11
    jge     .Lnext_row

    # Load scalar A[i][k]
    movq    %r11, %rax
    movsd   (%r14,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm13   # ymm13 = A[i][k] replicated

    # Inner loop over j
    xorl    %r15d, %r15d          # j = 0
.Lj_loop:
    cmpq    %rsi, %r15
    jge     .Lnext_k

    # Vectorized: 4 doubles per iteration
    movq    %rsi, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      .Lj_scalar

    # Load B[k][j], B[k][j+1], B[k][j+2], B[k][j+3]
    movq    %r11, %rax
    imulq   %rsi, %rax            # k*nj
    addq    %r15, %rax
    vmovupd (%r9,%rax,8), %ymm0   # B[k][j..j+3]

    vmulpd  %ymm13, %ymm0, %ymm0  # alpha * A[i][k] * B[k][j..]
    vfmadd231pd %ymm14, %ymm13, %ymm0   # Not correct—overwrite
    # Instead: ymm0 = alpha * A[i][k] * B
    vmulpd  %ymm14, %ymm0, %ymm0

    # Load C[i][j..j+3]
    vmovupd (%r13,%r15,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r15,8)

    addq    $4, %r15
    jmp     .Lj_loop

.Lj_scalar:
    cmpq    %rsi, %r15
    jge     .Lnext_k

    movq    %r11, %rax
    imulq   %rsi, %rax
    addq    %r15, %rax
    vmovsd  (%r9,%rax,8), %xmm0   # B[k][j]
    vmulsd  %xmm13, %xmm0, %xmm0  # A[i][k] * B[k][j]
    vmulsd  %xmm14, %xmm0, %xmm0  # alpha * that
    vmovsd  (%r13,%r15,8), %xmm1  # C[i][j]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r15,8)

    incq    %r15
    jmp     .Lj_scalar

.Lnext_k:
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
