.section .text
.globl gemm
.type gemm, @function

gemm:
    # System V AMD64 ABI:
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A
    # [RSP+8] = B (after return address, but we push 6 regs -> 48 bytes, so B at 8+48=56)
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %r8,  %r12        # C
    movq    %r9,  %rbx        # A
    movq    56(%rsp), %r11    # B

    # Precompute nj8 = nj * 8 (bytes per row of C and B)
    movq    %r14, %r10
    shlq    $3, %r10          # r10 = nj8

    # Broadcast alpha, beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha (4 doubles)
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta  (4 doubles)

    testq   %r15, %r15
    jle     .Lexit

    xorq    %rdi, %rdi            # i = 0
.Loop_i:
    # Compute C_i = C + i * nj8
    imulq   %r10, %rdi, %rax      # rax = i * nj8
    leaq    (%r12, %rax), %r9     # r9 = C_i base pointer

    # Scale row i of C by beta
    xorq    %rsi, %rsi            # j = 0
.Lscale_vec:
    cmpq    %r14, %rsi
    jge     .Lscale_rem
    vmovupd (%r9,%rsi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Lscale_vec

.Lscale_rem:
    movq    %r14, %rax
    andq    $3, %rax
    jz      .Lk_loop
    movq    %r14, %rsi
    subq    %rax, %rsi
.Lscale_scalar:
    cmpq    %r14, %rsi
    jge     .Lk_loop
    vmovsd  (%r9,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lscale_scalar

.Lk_loop:
    xorq    %rcx, %rcx            # k = 0
    # Compute A_i = A + i * nk8
    movq    %r13, %rax
    shlq    $3, %rax              # nk8 = nk * 8
    imulq   %rax, %rdi, %r8       # r8 = i * nk8
    leaq    (%rbx, %r8), %r8      # r8 = A_i base pointer

.Lk_iter:
    cmpq    %r13, %rcx
    jge     .Lnext_i

    # Load A[i,k] and broadcast to YMM3
    vmovsd  (%r8,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Compute B_k = B + k * nj8
    imulq   %r10, %rcx, %rax      # rax = k * nj8
    leaq    (%r11, %rax), %rax    # rax = B_k base pointer

    xorq    %rsi, %rsi            # j = 0
.Lj_vec:
    cmpq    %r14, %rsi
    jge     .Lj_rem
    vmovupd (%rax,%rsi,8), %ymm4      # B[k, j:j+3]
    vmovupd (%r9,%rsi,8), %ymm5       # C[i, j:j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm5   # C += alpha * A * B
    vmovupd %ymm5, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Lj_vec

.Lj_rem:
    movq    %r14, %rdx
    andq    $3, %rdx
    jz      .Lk_inc
    movq    %r14, %rsi
    subq    %rdx, %rsi
.Lj_scalar:
    cmpq    %r14, %rsi
    jge     .Lk_inc
    vmovsd  (%rax,%rsi,8), %xmm4      # B[k,j]
    vmovsd  (%r9,%rsi,8), %xmm5       # C[i,j]
    vfmadd231sd %xmm3, %xmm4, %xmm5   # C += alpha * A * B
    vmovsd  %xmm5, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lj_scalar

.Lk_inc:
    incq    %rcx
    jmp     .Lk_iter

.Lnext_i:
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Loop_i

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
