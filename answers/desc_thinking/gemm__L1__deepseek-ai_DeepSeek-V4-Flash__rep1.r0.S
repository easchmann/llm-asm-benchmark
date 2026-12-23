    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
    #           rcx=C, r8=A, r9=B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Rewrite alpha and beta into xmm registers
    vmovsd  %xmm0, %xmm10
    vmovsd  %xmm1, %xmm11

    # Convert ni, nj, nk to 64-bit (just for clarity)
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk

    # Prepare constants
    vxorpd  %xmm12, %xmm12, %xmm12   # zero

    # Loop over rows i
    xorq    %r15, %r15          # r15 = i
.Lrow_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    # Compute row offset: i*nj for C, i*nk for A
    movq    %r15, %rax
    imulq   %r13, %rax          # rax = i*nj
    leaq    (%rcx,%rax,8), %r10 # r10 = &C[i][0]
    movq    %r15, %rax
    imulq   %r14, %rax          # rax = i*nk
    leaq    (%r8,%rax,8), %r11  # r11 = &A[i][0]

    # Step 1: C[i][j] = beta * C[i][j]
    xorq    %rbx, %rbx          # j = 0
.Lbeta_loop:
    cmpq    %r13, %rbx
    jge     .Lbeta_done
    movsd   (%r10,%rbx,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx,8)
    incq    %rbx
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: for k = 0 .. nk-1:
    xorq    %rdx, %rdx          # k = 0
.Lk_loop:
    cmpq    %r14, %rdx
    jge     .Lnext_row

    # Load alpha * A[i][k]
    movsd   (%r11,%rdx,8), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0   # xmm0 = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [a,a,a,a] (for avx2, but we'll use scalar per element for simplicity)

    # For each j: C[i][j] += alpha*A[i][k]*B[k][j]
    xorq    %rbx, %rbx          # j = 0
.Lj_loop:
    cmpq    %r13, %rbx
    jge     .Lk_next

    # Compute B[k][j] = B[k*nj + j]
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movsd   (%r9,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # alpha*A[i][k]*B[k][j]
    movsd   (%r10,%rbx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rbx,8)

    incq    %rbx
    jmp     .Lj_loop
.Lk_next:
    incq    %rdx
    jmp     .Lk_loop

.Lnext_row:
    incq    %r15
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemm, .-gemm
