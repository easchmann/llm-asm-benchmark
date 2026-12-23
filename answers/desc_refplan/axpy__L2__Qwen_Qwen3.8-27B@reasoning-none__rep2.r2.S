    .globl axpy
    .type  axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # All caller-saved, no stack usage

    # Broadcast a to ymm0 (broadcast low 64 bits to all 4 lanes)
    vmovddup   ymm0, xmm0

    # Compute rax = n & ~3 (largest multiple of 4 <= n)
    mov        rax, rdi
    and        rax, -4

    # rcx = current index
    xor        rcx, rcx

    # Vector loop: process 4 doubles at a time
    cmp        rcx, rax
    jge        .Lscalar_start

.Lvector_loop:
    # Address of x[rcx] and y[rcx]
    lea        r8, [rsi + rcx*8]
    lea        r9, [rdx + rcx*8]

    # Load 4 doubles from x
    vmovupd    ymm1, [r8]
    # Multiply by a
    vmulpd     ymm1, ymm1, ymm0
    # Load 4 doubles from y
    vmovupd    ymm2, [r9]
    # Add
    vaddpd     ymm1, ymm1, ymm2
    # Store result to y
    vmovupd    [r9], ymm1

    add        rcx, 4
    cmp        rcx, rax
    jl         .Lvector_loop

.Lscalar_start:
    # Scalar loop for remaining elements
    cmp        rcx, rdi
    je         .Ldone

.Lscalar_loop:
    lea        r8, [rsi + rcx*8]
    lea        r9, [rdx + rcx*8]

    # y[rcx] = y[rcx] + a * x[rcx]
    vmovsd     xmm1, [r8]
    vmulsd     xmm1, xmm1, xmm0
    vmovsd     xmm2, [r9]
    vaddsd     xmm1, xmm1, xmm2
    vmovsd     [r9], xmm1

    add        rcx, 1
    cmp        rcx, rdi
    jl         .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size  axpy, .-axpy
