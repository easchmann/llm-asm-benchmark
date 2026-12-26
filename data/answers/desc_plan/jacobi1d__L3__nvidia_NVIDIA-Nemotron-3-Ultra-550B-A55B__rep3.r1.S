.section .rodata
.align 8
one_third:
    .quad 0x3fd5555555555555   # 1.0/3.0 as IEEE 754 double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved R12 (will hold n)
    pushq   %r12

    # Arguments per System V AMD64 ABI:
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rsi, %r12        # R12 = n (preserved across outer loop)
    movq    %rdi, %r8         # R8  = tsteps (outer loop counter)
    movq    %rdx, %r10        # R10 = base pointer of A
    movq    %rcx, %r11        # R11 = base pointer of B

    # Load constant 1/3 into YMM15 (broadcast to all four lanes)
    vbroadcastsd one_third(%rip), %ymm15

    # If tsteps == 0, skip everything (though spec says tsteps >= 1)
    testq   %r8, %r8
    jz      .Lend

.Louter:
    # ------------------------------------------------------------
    # First inner loop: update interior of B from A
    # ------------------------------------------------------------
    # Compute vec_count = (n-2)/4, rem_count = (n-2)%4
    movq    %r12, %rax        # rax = n
    subq    $2, %rax          # rax = n-2
    movq    %rax, %rcx
    shrq    $2, %rcx          # rcx = vec_count
    andq    $3, %rax          # rax = rem_count
    movq    %rax, %r9         # r9 = rem_count

    # Set up pointers for vector loop (B[i] from A[i-1], A[i], A[i+1])
    # i starts at 1, so:
    #   rsi = A + 0*8   (A[i-1])
    #   rdx = A + 1*8   (A[i])
    #   rax = A + 2*8   (A[i+1])
    #   rdi = B + 1*8   (destination B[i])
    movq    %r10, %rsi
    leaq    8(%r10), %rdx
    leaq    16(%r10), %rax
    leaq    8(%r11), %rdi

    # Vector loop (processes 4 doubles per iteration)
    testq   %rcx, %rcx
    jz      .Lrem1
.Lvec1:
    vmovupd (%rsi), %ymm0        # load A[i-1 .. i+2]
    vmovupd (%rdx), %ymm1        # load A[i   .. i+3]
    vmovupd (%rax), %ymm2        # load A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0  # ymm0 = A[i-1]+A[i]
    vaddpd  %ymm2, %ymm0, %ymm0  # ymm0 = sum of three
    vmulpd  %ymm15, %ymm0, %ymm0 # multiply by 1/3
    vmovupd %ymm0, (%rdi)        # store to B[i .. i+3]

    addq    $32, %rsi            # advance by 4 doubles (32 bytes)
    addq    $32, %rdx
    addq    $32, %rax
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec1

    # Scalar remainder loop (0..3 elements)
.Lrem1:
    testq   %r9, %r9
    jz      .Lsecond_inner
.Lrem1_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rax
    addq    $8, %rdi
    decq    %r9
    jnz     .Lrem1_loop

    # ------------------------------------------------------------
    # Second inner loop: update interior of A from B
    # ------------------------------------------------------------
.Lsecond_inner:
    # Recompute counts (same n)
    movq    %r12, %rax
    subq    $2, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    $3, %rax
    movq    %rax, %r9

    # Pointers for A from B (swap roles of A and B)
    movq    %r11, %rsi           # B base
    leaq    8(%r11), %rdx
    leaq    16(%r11), %rax
    leaq    8(%r10), %rdi        # destination A+8

    testq   %rcx, %rcx
    jz      .Lrem2
.Lvec2:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rax
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec2

.Lrem2:
    testq   %r9, %r9
    jz      .Louter_dec
.Lrem2_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rax
    addq    $8, %rdi
    decq    %r9
    jnz     .Lrem2_loop

    # ------------------------------------------------------------
    # End of one outer iteration
    # ------------------------------------------------------------
.Louter_dec:
    decq    %r8
    jnz     .Louter

.Lend:
    popq    %r12
    ret

.size jacobi1d, .-jacobi1d
