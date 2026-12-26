    .file   "scal.s"
    .globl  scal
    .type   scal, @function

scal:
    # System V: n in rdi, x in rsi, a in xmm0
    # We'll process the vector part (multiples of 4) and then the scalar tail.

    # Save n in rcx for later use (scalar loop limit)
    movq    %rdi, %rcx

    # Compute the number of elements to process in the vector part:
    # rax = n & ~3 (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Create a broadcast of a in ymm0.
    # a is in xmm0 (the low 64 bits). We'll spill it to the stack for vbroadcastsd.
    # But wait, we can use a simpler approach with vinsertf128 or just
    # use the fact that we can broadcast from a register using a two-step process.
    #
    # Actually, the simplest and most reliable way without extra instructions:
    # We can use vbroadcastsd from memory, but a is in a register.
    # Alternative: use vmulps approach? No.
    #
    # Let me use the stack spill method cleanly:
    subq    $8, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    addq    $8, %rsp
    # Now ymm0 = [a, a, a, a]

    # Vector loop: process 4 doubles at a time
    # We iterate while rcx < rax (where rcx is the current index)
    # rcx starts at 0

    testq   %rax, %rax
    jz      .Lscalar

.Lvector:
    # rsi + rcx*8 gives the address of x[rcx]
    leaq    (%rsi, %rcx, 8), %rdx

    # Load 4 consecutive doubles (32 bytes)
    vmovupd (%rdx), %ymm1

    # Multiply by the broadcast scalar
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store back
    vmovupd %ymm1, (%rdx)

    # Advance by 4 elements
    addq    $4, %rcx

    # Check if we've processed all vector elements
    cmpq    %rax, %rcx
    jl      .Lvector

    # Fall through to scalar tail

.Lscalar:
    # Process remaining elements: rcx to n-1 (original n in rdi, saved in rcx? 
    # Wait, we saved n in rcx at the start, but we've been using rcx as the loop counter.
    # We need to compare against the original n. Let's use rdi for that.
    # Actually, rdi still holds n (we only read from it, didn't modify it).
    # So we loop while rcx < rdi.

    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalarloop:
    leaq    (%rsi, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalarloop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
