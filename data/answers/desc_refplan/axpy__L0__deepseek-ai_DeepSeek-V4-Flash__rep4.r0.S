.section .text
.globl axpy
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Compute n rounded down to multiple of 4 for vector loop
    movq    %rdi, %rax
    andq    $-4, %rax                # rax = n & ~3

    # Broadcast a into all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop index begins at 0
    xorl    %ecx, %ecx

    # Check if vector loop should run (rax > 0)
    testq   %rax, %rax
    jz      .Lscalar_loop

.Lvector_loop:
    # Load x[i..i+3] (4 doubles) unaligned
    vmovupd (%rsi,%rcx,8), %ymm1
    # ymm1 = a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load y[i..i+3], add, store back
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_loop:
    # Handle remaining elements: i from rcx to n-1
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar_iter:
    # Load x[i]
    vmovsd  (%rsi,%rcx,8), %xmm1
    # multiply by a
    vmulsd  %xmm0, %xmm1, %xmm1
    # add y[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    # store back
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_iter

.Ldone:
    vzeroupper
    ret
