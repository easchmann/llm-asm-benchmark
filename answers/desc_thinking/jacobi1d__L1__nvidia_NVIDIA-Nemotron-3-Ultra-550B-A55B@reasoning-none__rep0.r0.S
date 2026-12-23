    .section .text
    .globl jacobi1d
    .type jacobi1d, @function
    .align 32

jacobi1d:
    # ------------------------------------------------------------
    # System V AMD64 ABI register mapping on entry:
    #   rdi = tsteps  (64‑bit)
    #   rsi = n       (64‑bit)
    #   rdx = A       (pointer to double, 8‑byte aligned)
    #   rcx = B       (pointer to double, 8‑byte aligned)
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # tsteps (loop counter)
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A base
    movq    %rcx, %r13          # B base

    # Pre‑compute 1.0/3.0 in ymm0 (broadcast to 4 lanes)
    vmovsd  .LC_one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Number of interior elements that are updated: n-2
    movq    %r14, %rax
    subq    $2, %rax            # rax = n-2
    testq   %rax, %rax
    jle     .L_tsteps_done      # n < 3 should not happen per contract, but be safe

    # We will process 4 doubles per AVX iteration.
    # Compute iteration counts:
    #   vec_iter = (n-2) / 4
    #   rem      = (n-2) % 4
    movq    %rax, %r8
    shrq    $2, %r8             # r8 = vec_iter
    andq    $3, %rax            # rax = rem (0..3)

    # Save loop invariants in non‑volatile registers
    movq    %r8, %rbx           # rbx = vec_iter
    movq    %rax, %rbp          # rbp = rem

    # Address of A[1] and B[1] (first interior element)
    leaq    8(%r12), %r9        # &A[1]
    leaq    8(%r13), %r10       # &B[1]

.L_tsteps_loop:
    # --------------------------------------------------------
    # First kernel: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # --------------------------------------------------------
    testq   %rbx, %rbx
    jz      .L_B_scalar

    # Vectorised part (4 elements per iteration)
    xorl    %eax, %eax          # index = 0
.L_B_vec_loop:
    # Load A[i-1], A[i], A[i+1] for 4 consecutive i
    vmovupd (%r9,%rax,8), %ymm1         # A[i]   (4 elements)
    vmovupd -8(%r9,%rax,8), %ymm2       # A[i-1]
    vmovupd 8(%r9,%rax,8), %ymm3        # A[i+1]

    vaddpd  %ymm2, %ymm1, %ymm1         # A[i-1] + A[i]
    vaddpd  %ymm3, %ymm1, %ymm1         # + A[i+1]
    vmulpd  %ymm0, %ymm1, %ymm1         # * (1/3)

    vmovupd %ymm1, (%r10,%rax,8)        # store to B[i]

    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .L_B_vec_loop

.L_B_scalar:
    # Remainder loop (0..3 elements)
    testq   %rbp, %rbp
    jz      .L_B_done
    movq    %rbp, %rcx
    leaq    (%r9,%rax,8), %r8           # &A[i]
    leaq    (%r10,%rax,8), %r11         # &B[i]
.L_B_rem_loop:
    vmovsd  -8(%r8), %xmm1              # A[i-1]
    vaddsd  (%r8), %xmm1, %xmm1         # + A[i]
    vaddsd  8(%r8), %xmm1, %xmm1        # + A[i+1]
    vmulsd  %xmm0, %xmm1, %xmm1         # * 1/3
    vmovsd  %xmm1, (%r11)               # B[i]
    addq    $8, %r8
    addq    $8, %r11
    decq    %rcx
    jne     .L_B_rem_loop

.L_B_done:
    # --------------------------------------------------------
    # Second kernel: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # --------------------------------------------------------
    testq   %rbx, %rbx
    jz      .L_A_scalar

    xorl    %eax, %eax
.L_A_vec_loop:
    vmovupd (%r10,%rax,8), %ymm1        # B[i]
    vmovupd -8(%r10,%rax,8), %ymm2      # B[i-1]
    vmovupd 8(%r10,%rax,8), %ymm3       # B[i+1]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r9,%rax,8)         # store to A[i]

    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .L_A_vec_loop

.L_A_scalar:
    testq   %rbp, %rbp
    jz      .L_A_done
    movq    %rbp, %rcx
    leaq    (%r10,%rax,8), %r8          # &B[i]
    leaq    (%r9,%rax,8), %r11          # &A[i]
.L_A_rem_loop:
    vmovsd  -8(%r8), %xmm1              # B[i-1]
    vaddsd  (%r8), %xmm1, %xmm1         # + B[i]
    vaddsd  8(%r8), %xmm1, %xmm1        # + B[i+1]
    vmulsd  %xmm0, %xmm1, %xmm1         # * 1/3
    vmovsd  %xmm1, (%r11)               # A[i]
    addq    $8, %r8
    addq    $8, %r11
    decq    %rcx
    jne     .L_A_rem_loop

.L_A_done:
    decq    %r15
    jne     .L_tsteps_loop

.L_tsteps_done:
    # Restore non‑volatile registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC_one_third:
    .long 0x55555555
    .long 0x3FD55555    # double 1.0/3.0 ≈ 0.33333333333333331
