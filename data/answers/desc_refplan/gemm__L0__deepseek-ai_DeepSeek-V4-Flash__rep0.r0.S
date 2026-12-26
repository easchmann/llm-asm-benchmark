    .text
    .globl gemm
gemm:
    pushq   %rbx
    movq    %rsi, %rbx          # rbx = nj
    andq    $-4, %rbx           # rbx = nj & ~3  (vector cols count)

    vbroadcastsd %xmm1, %ymm5   # beta broadcast

    # rdi = i loop counter (ni)
    # rcx = C row pointer
    # r8  = A row pointer

.Lrow_loop:
    testq   %rbx, %rbx
    je      .Lscal_scalar_beta

    # vector beta scaling
    xorl    %eax, %eax
.Lbeta_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lbeta_vec

.Lscal_scalar_beta:
    movq    %rsi, %rax
    cmpq    %rbx, %rax
    jbe     .Lbeta_done
.Lbeta_scalar:
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lbeta_scalar

.Lbeta_done:
    # k loop
    xorl    %r11d, %r11d        # k = 0
    movq    %r9, %r10           # B row pointer = B

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # s = alpha * A[i][k]
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2   # broadcast s

    # vector part j = 0..rbx step 4
    xorl    %eax, %eax
    testq   %rbx, %rbx
    je      .Lscalar_k
.Lvec_k:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_k

.Lscalar_k:
    movq    %rsi, %rax
    cmpq    %rbx, %rax
    jbe     .Lk_next
.Lscalar_loop:
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%rcx,%rax,8), %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_loop

.Lk_next:
    addq    %rsi, %r10          # advance B row by nj
    incq    %r11
    jmp     .Lk_loop

.Lk_done:
    # advance C row and A row
    shlq    $3, %rsi            # rsi = nj*8 (bytes)
    addq    %rsi, %rcx          # C += nj*8
    shlq    $3, %rdx            # rdx = nk*8 (bytes)
    addq    %rdx, %r8           # A += nk*8
    shrq    $3, %rsi            # restore nj
    shrq    $3, %rdx            # restore nk

    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    popq    %rbx
    ret
