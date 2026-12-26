    .text
    .globl gemm
    .type gemm, @function
gemm:
    # System V AMD64 ABI:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = *C, r8 = *A, r9 = *B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Check dimensions
    testq   %rdi, %rdi
    jle     .Lexit
    testq   %rsi, %rsi
    jle     .Lexit

    # Note: nk >= 1 is guaranteed by the problem statement,
    # but even if nk == 0, we still need to do the beta scaling.
    # The code below handles nk == 0 naturally (the k loop just does nothing).

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = C
    movq    %r8,  %rbx          # rbx = A
    # r9 remains = B

    # Save alpha and beta to callee-saved XMM registers via XMM8/XMM9
    # (We'll use xmm14/15 directly, but they are caller-saved in System V;
    #  actually XMM0-15 are all caller-saved in SysV, but for integer loop
    #  counters we preserve them on the stack; for XMM we just use them
    #  because nothing else clobbers them in this function.)

    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha broadcast
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta broadcast

    # Strides
    leaq    (,%r13, 8), %r10    # r10 = nj * 8 = C/B row stride

    # Outer loop: i = 0 .. ni-1
    xorq    %rdi, %rdi          # rdi = i

.Lrow_loop:
    cmpq    %r12, %rdi
    jge     .Lexit

    # Compute pointers for row i
    movq    %rdi, %rax
    imulq   %r10, %rax          # rax = i * nj * 8
    leaq    (%r15, %rax), %rsi  # rsi = &C[i][0]

    # --- PHASE 1: C = beta * C ---
    movq    %rsi, %rax          # rax = C pointer
    movq    %r13, %rcx          # rcx = j counter (nj)

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_scalar

    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_scalar:
    testq   %rcx, %rcx
    jz      .Lscale_done

.Lscale_s_loop:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_s_loop

.Lscale_done:
    # --- PHASE 2: Accumulate over k ---
    # A_row pointer = A + i * nk * 8
    movq    %rdi, %rax          # i
    imulq   %r14, %rax          # i * nk
    leaq    (%rbx, %rax, 8), %r11   # r11 = &A[i][0]

    xorq    %r8, %r8            # r8 = k

.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lnext_row

    # Load A[i][k], multiply by alpha, broadcast
    vmovsd  (%r11), %xmm13
    vmulsd  %xmm14, %xmm13, %xmm13
    vbroadcastsd %xmm13, %ymm13

    addq    $8, %r11            # advance A pointer

    # B_row pointer = B + k * nj * 8
    movq    %r8, %rax           # k
    imulq   %r13, %rax          # k * nj
    leaq    (%r9, %rax, 8), %rcx # rcx = &B[k][0]

    # C pointer (reset to start of row)
    movq    %rsi, %rdx          # rdx = &C[i][0]

    # Inner j loop
    movq    %r13, %rax          # rax = j counter (nj)

.Lj_vec:
    cmpq    $4, %rax
    jl      .Lj_scalar

    vmovupd (%rcx), %ymm0       # load B[k][j..j+3]
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .Lj_vec

.Lj_scalar:
    testq   %rax, %rax
    jz      .Lk_advance

.Lj_s_loop:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rax
    jnz     .Lj_s_loop

.Lk_advance:
    incq    %r8
    jmp     .Lk_loop

.Lnext_row:
    incq    %rdi
    jmp     .Lrow_loop

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
