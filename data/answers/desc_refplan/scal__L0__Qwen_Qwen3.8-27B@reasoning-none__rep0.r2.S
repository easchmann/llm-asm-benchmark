    .file   "scal.s"
    .globl  scal
    .type   scal, @function

scal:
    # System V: n in rdi, x in rsi, a in xmm0

    # Save n in rcx for the scalar tail comparison
    movq    %rdi, %rcx

    # Compute the number of elements to process in the vector part:
    # rax = n & ~3 (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a (in xmm0) to all four 64-bit lanes of ymm0
    # Use shuffle to get the upper 64 bits from the lower, then combine
    # Simpler: move to stack and broadcast from there
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    addq    $16, %rsp

    # If n < 4, skip the vector loop entirely
    cmpq    $4, %rdi
    jl      .Lscalar

    # Vector loop: process 4 doubles at a time
    # i = 0; while (i < rax) { ... i += 4; }
    xorl    %ecx, %ecx          # i = 0 (we'll use ecx as 32-bit since n is long but index fits)
    # Actually, we should use 64-bit for safety, but n is long. Let's use rdx as index? 
    # No, let's stick with the plan: use rdx as the loop counter for vector part?
    # The plan says rcx is the element index. But we saved n in rcx. 
    # Let's use rdx as the vector loop index to avoid clobbering rcx (which holds n).
    xorl    %edx, %edx          # rdx = 0

    # Check if there are any vector iterations
    cmpq    $0, %rax
    je      .Lscalar

.Lvector:
    # Address = x + 8 * rdx
    leaq    (%rsi, %rdx, 8), %r8

    # Load 4 doubles
    vmovupd (%r8), %ymm1

    # Multiply
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store
    vmovupd %ymm1, (%r8)

    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .Lvector

    # After the vector loop, rdx holds the number of elements processed (which is rax)
    # We need to process the tail from index rdx to n-1
    # Move rdx to rcx so we can use the scalar loop with rcx
    movq    %rdx, %rcx

.Lscalar:
    # rcx is the current index, rdi is n
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalarloop:
    leaq    (%rsi, %rcx, 8), %r8
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalarloop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
