    .globl axpy
    .text
    .p2align 4

axpy:
    # Argument mapping (System V x86-64):
    #   RDI = n
    #   XMM0 = a
    #   RSI = x
    #   RDX = y

    # Save scalar a for tail processing
    movapd    xmm1, xmm0       # XMM1 = scalar a

    # Broadcast a to vector form in YMM0
    vbroadcastsd ymm0, xmm0    # YMM0 = [a, a, a, a]

    # Compute n/4 and n%4
    movq      rax, rdi         # RAX = n
    shrq      rax, 2           # RAX = n / 4
    # remainder is in RDI
    andq      rdi, $3          # RDI = n % 4

    # Main vector loop: iterate RAX times
    testq     rax, rax
    jz        .Ltail

.Lloop:
    # Load 4 doubles from x
    vmovupd   ymm2, (rsi)
    # Multiply by a
    vmulpd    ymm2, ymm0
    # Load 4 doubles from y
    vmovupd   ymm3, (rdx)
    # Add
    vaddpd    ymm2, ymm3
    # Store result to y
    vmovupd   (rdx), ymm2

    addq      $32, rsi
    addq      $32, rdx
    decq      rax
    jnz       .Lloop

    # After main loop, RSI and RDX point to the start of the remainder
    # (they were advanced by 32 per iteration, total 32*(n/4) bytes)

.Ltail:
    # Process up to 3 remaining elements
    testq     rdi, rdi
    jz        .Ldone

.Ltail1:
    # First element
    vmovsd    xmm2, (rsi)
    vmulpd    xmm2, xmm1       # a * x[i]
    vmovsd    xmm3, (rdx)
    vaddsd    xmm2, xmm3
    vmovsd    (rdx), xmm2
    addq      $8, rsi
    addq      $8, rdx
    decq      rdi
    testq     rdi, rdi
    jz        .Ldone

.Ltail2:
    # Second element
    vmovsd    xmm2, (rsi)
    vmulpd    xmm2, xmm1
    vmovsd    xmm3, (rdx)
    vaddsd    xmm2, xmm3
    vmovsd    (rdx), xmm2
    addq      $8, rsi
    addq      $8, rdx
    decq      rdi
    testq     rdi, rdi
    jz        .Ldone

.Ltail3:
    # Third element
    vmovsd    xmm2, (rsi)
    vmulpd    xmm2, xmm1
    vmovsd    xmm3, (rdx)
    vaddsd    xmm2, xmm3
    vmovsd    (rdx), xmm2

.Ldone:
    ret
