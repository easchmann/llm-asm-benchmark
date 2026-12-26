    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movsd   %xmm0, -8(%rbp)         # store alpha

    movq    %rdi, %r12              # m
    movq    %rsi, %r13              # n
    movq    %rcx, %r14              # A
    movq    %r8,  %r15              # B

    # Allocate sum buffer, size = n*8, align to 32
    movq    %r13, %rax
    shlq    $3, %rax                # n * 8
    addq    $31, %rax
    andq    $-32, %rax              # round size up to multiple of 32
    subq    %rax, %rsp
    andq    $-32, %rsp              # align stack pointer to 32
    movq    %rsp, %rbx              # rbx = sum buffer

    # n_vec = n & ~3 (number of elements handled in vector loops)
    movq    %r13, %rcx
    andq    $-4, %rcx

    xorq    %r9, %r9                # i = 0

i_loop:
    # Zero the sum buffer
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              # j = 0
    testq   %rcx, %rcx
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lzero_vec
.Lzero_tail:
    cmpq    %r13, %rax
    jge     .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lzero_tail_loop
.Lzero_done:

    # k = i + 1
    movq    %r9, %r10
    incq    %r10
    cmpq    %r12, %r10
    jge     .Lno_k

.Lk_loop:
    # Load a = A[k*m + i]
    movq    %r10, %rax
    imulq   %r12, %rax              # k*m
    addq    %r9, %rax               # + i
    leaq    (%r14,%rax,8), %r11     # addr of A[k*m+i]
    vmovsd  (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = a (broadcast)

    # Point r11 to B[k][0]
    movq    %r10, %rdx
    imulq   %r13, %rdx              # k*n
    leaq    (%r15,%rdx,8), %r11

    # Vector update for columns 0..n_vec-1
    xorq    %rax, %rax              # j = 0
    testq   %rcx, %rcx
    jz      .Lk_tail
.Lk_vec_loop:
    vmovupd (%rbx,%rax,8), %ymm0    # sum[j]
    vmovupd (%r11,%rax,8), %ymm1    # B[k][j]
    vmulpd  %ymm2, %ymm1, %ymm1     # a * B[k][j]
    vaddpd  %ymm1, %ymm0, %ymm0     # sum += a*B[k][j]
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lk_vec_loop

.Lk_tail:
    cmpq    %r13, %rax
    jge     .Lk_done
.Lk_tail_loop:
    vmovsd  (%rbx,%rax,8), %xmm0    # sum[j]
    vmovsd  (%r11,%rax,8), %xmm1    # B[k][j]
    vmulsd  %xmm2, %xmm1, %xmm1     # a * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += a*B[k][j]
    vmovsd  %xmm0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lk_tail_loop
.Lk_done:

    incq    %r10
    cmpq    %r12, %r10
    jl      .Lk_loop

.Lno_k:
    # Final update: B[i][j] = alpha * (B[i][j] + sum[j])
    vmovsd  -8(%rbp), %xmm3
    vbroadcastsd %xmm3, %ymm3       # ymm3 = alpha (broadcast)

    # Point r11 to B[i][0]
    movq    %r9, %rdx
    imulq   %r13, %rdx              # i*n
    leaq    (%r15,%rdx,8), %r11

    xorq    %rax, %rax              # j = 0
    testq   %rcx, %rcx
    jz      .Lfin_tail
.Lfin_vec_loop:
    vmovupd (%r11,%rax,8), %ymm0    # old B[i][j]
    vmovupd (%rbx,%rax,8), %ymm1    # sum[j]
    vaddpd  %ymm0, %ymm1, %ymm1     # B[i][j] + sum
    vmulpd  %ymm3, %ymm1, %ymm1     # alpha * (B + sum)
    vmovupd %ymm1, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lfin_vec_loop

.Lfin_tail:
    cmpq    %r13, %rax
    jge     .Lfin_done
.Lfin_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm0    # old B[i][j]
    vmovsd  (%rbx,%rax,8), %xmm1    # sum[j]
    vaddsd  %xmm0, %xmm1, %xmm1     # B + sum
    vmulsd  -8(%rbp), %xmm1, %xmm1  # alpha * (B + sum)
    vmovsd  %xmm1, (%r11,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lfin_tail_loop
.Lfin_done:

    incq    %r9
    cmpq    %r12, %r9
    jl      .Li_loop

    # Epilogue
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
