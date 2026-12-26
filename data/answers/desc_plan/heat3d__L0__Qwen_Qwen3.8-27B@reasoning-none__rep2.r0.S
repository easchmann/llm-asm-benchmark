    .globl heat3d
    .text
    .align 16
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Constants
    movq    $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm0
    vinsertf128 $0, %xmm0, %ymm0, %ymm0
    movq    $0x3FD0000000000000, %rax
    vmovq   %rax, %xmm1
    vinsertf128 $0, %xmm1, %ymm1, %ymm1

    # n2_8 = n*n*8, n8 = n*8
    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax          # rax = n*n*8
    movq    %rax, %rbx        # rbx = n*n*8
    movq    %r13, %rax
    salq    $3, %rax          # rax = n*8
    movq    %rax, %rcx        # rcx = n*8

.Ltstep:
    testq   %r12, %r12
    jle     .Lend

    # ---------- Pass 1: B = f(A) ----------
    movq    $1, %rax          # i
.Lp1_i:
    # i < n-1 check: i <= n-2
    movq    %r13, %rcx
    subq    $2, %rcx          # rcx = n-2
    cmpq    %rax, %rcx
    jg      .Lp1_done
    movq    %rax, %r8         # r8 = i

    # row offsets for A and B at this i
    movq    %r8, %rax
    imulq   %rbx, %rax        # rax = i*n*n*8
    leaq    (%r14, %rax), %r9    # r9 = A + i*n*n*8
    leaq    (%r15, %rax), %r10   # r10 = B + i*n*n*8

    movq    $1, %rax          # j
.Lp1_j:
    cmpq    %rcx, %rax
    jg      .Lp1_inext
    movq    %rax, %r11        # r11 = j

    # A row for (i,j): r9 + j*n*8
    movq    %r11, %rax
    imulq   %rcx, %rax        # wait, rcx was n-2, need n*8
    # reload n*8
    # use saved values: we need n*8
    # Let me just recompute or store n*8 elsewhere.
    # Actually rbx = n*n*8, and n*8 = rbx/n which is awkward.
    # Let me store n*8 in a callee-saved reg or recompute.
    movq    %r13, %rax
    salq    $3, %rax          # rax = n*8
    movq    %r11, %rbx
    imulq   %rax, %rbx        # rbx = j*n*8
    leaq    (%r9, %rbx), %rbx  # rbx = A[i,j] row
    leaq    (%r10, %rbx), %r10 # r10 = B[i,j] row

    # Neighbor rows in A:
    # A[i-1,j] = rbx - n*n*8
    # A[i+1,j] = rbx + n*n*8
    # A[i,j-1] = rbx - n*8
    # A[i,j+1] = rbx + n*8
    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax          # rax = n*n*8
    leaq    (%rbx, -%rax), %r11  # r11 = A[i-1,j]
    leaq    (%rbx, %rax),  %r12  # r12 = A[i+1,j]
    movq    %r13, %rax
    salq    $3, %rax          # rax = n*8
    leaq    (%rbx, -%rax), %r13  # r13 = A[i,j-1]
    leaq    (%rbx, %rax),  %r14  # r14 = A[i,j+1]
    # rbx = A[i,j], r10 = B[i,j], r11 = A[i-1,j], r12 = A[i+1,j], r13 = A[i,j-1], r14 = A[i,j+1]

    # k loop: k = 1 to n-2
    movq    $1, %rax          # k
.Lp1_k:
    cmpq    %rcx, %rax        # rcx = n-2
    jg      .Lp1_jnext
    movq    %rax, %r8         # r8 = k

    # Load stencil values (scalar for simplicity in remainder handling)
    # A[i,j,k]
    leaq    (%rbx, %r8, 8), %rax
    vmovsd  (%rax), %xmm2
    # A[i-1,j,k]
    leaq    (%r11, %r8, 8), %rax
    vmovsd  (%rax), %xmm3
    # A[i+1,j,k]
    leaq    (%r12, %r8, 8), %rax
    vmovsd  (%rax), %xmm4
    # A[i,j-1,k]
    leaq    (%r13, %r8, 8), %rax
    vmovsd  (%rax), %xmm5
    # A[i,j+1,k]
    leaq    (%r14, %r8, 8), %rax
    vmovsd  (%rax), %xmm6
    # A[i,j,k-1]
    leaq    (%rbx, %r8, 8), %rax
    subq    $8, %rax
    vmovsd  (%rax), %xmm7
    # A[i,j,k+1]
    leaq    (%rbx, %r8, 8), %rax
    addq    $8, %rax
    vmovsd  (%rax), %xmm0

    # sum neighbors: xmm3+xmm4+xmm5+xmm6+xmm7+xmm0
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    # xmm3 = sum of 6 neighbors
    # result = 0.125*xmm3 + 0.25*xmm2
    # Use scalar 0.125 and 0.25
    vmulsd  %xmm0, %xmm3, %xmm3   # wait, xmm0 was A[i,j,k+1], not 0.125
    # I overwrote xmm0! Need to load 0.125 separately.
    # Let me use different registers.

    # This scalar approach is messy. Let me just do straightforward scalar with proper constant loading.
    # Redo: store results properly.
    # For now, continue with a corrected scalar computation:
    # We need constants. Load them each time or keep in unused regs.
    # Since we're in scalar k-loop, let's just compute directly.

    # Actually let me just write clean scalar code for the k-loop:
    # result = 0.125*(A[i+1,j,k] + A[i-1,j,k] + A[i,j+1,k] + A[i,j-1,k] + A[i,j,k+1] + A[i,j,k-1])
    #        + 0.25*A[i,j,k]

    # Reload everything cleanly:
    leaq    (%rbx, %r8, 8), %rax
    vmovsd  (%rax), %xmm2          # A[i,j,k]
    leaq    (%r11, %r8, 8), %rax
    vmovsd  (%rax), %xmm3          # A[i-1,j,k]
    leaq    (%r12, %r8, 8), %rax
    vmovsd  (%rax), %xmm4          # A[i+1,j,k]
    leaq    (%r13, %r8, 8), %rax
    vmovsd  (%rax), %xmm5          # A[i,j-1,k]
    leaq    (%r14, %r8, 8), %rax
    vmovsd  (%rax), %xmm6          # A[i,j+1,k]
    leaq    (%rbx, %r8, 8), %rax
    subq    $8, %rax
    vmovsd  (%rax), %xmm7          # A[i,j,k-1]
    leaq    (%rbx, %r8, 8), %rax
    addq    $8, %rax
    vmovsd  (%rax), %xmm1          # A[i,j,k+1]

    # sum = xmm3+xmm4+xmm5+xmm6+xmm7+xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    # xmm3 = sum of 6 neighbors
    # load 0.125
    movq    $0x3FC0000000000000, %rax
    vmovsd  %rax, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1   # 0.125 * sum
    # load 0.25
    movq    $0x3FD0000000000000, %rax
    vmovsd  %rax, %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3   # 0.25 * A[i,j,k]
    vaddsd  %xmm1, %xmm3, %xmm3   # result
    # store to B[i,j,k]
    leaq    (%r10, %r8, 8), %rax
    vmovsd  %xmm3, (%rax)

    addq    $1, %rax
    jmp     .Lp1_k

.Lp1_jnext:
    addq    $1, %rax
    jmp     .Lp1_j

.Lp1_inext:
    addq    $1, %rax
    jmp     .Lp1_i

.Lp1_done:
    # ---------- Pass 2: A = f(B) ----------
    # Same structure but swap A and B
    movq    $1, %rax
.Lp2_i:
    movq    %r13, %rcx
    subq    $2, %rcx
    cmpq    %rax, %rcx
    jg      .Lp2_done
    movq    %rax, %r8
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%r15, %rax), %r9    # r9 = B + i*n*n*8
    leaq    (%r14, %rax), %r10   # r10 = A + i*n*n*8

    movq    $1, %rax
.Lp2_j:
    cmpq    %rcx, %rax
    jg      .Lp2_inext
    movq    %rax, %r11
    movq    %r13, %rax
    salq    $3, %rax
    movq    %r11, %rbx
    imulq   %rax, %rbx
    leaq    (%r9, %rbx), %rbx    # rbx = B[i,j]
    leaq    (%r10, %rbx), %r10   # r10 = A[i,j]

    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    (%rbx, -%rax), %r11  # r11 = B[i-1,j]
    leaq    (%rbx, %rax),  %r12  # r12 = B[i+1,j]
    movq    %r13, %rax
    salq    $3, %rax
    leaq    (%rbx, -%rax), %r13  # r13 = B[i,j-1]
    leaq    (%rbx, %rax),  %r14  # r14 = B[i,j+1]

    movq    $1, %rax
.Lp2_k:
    cmpq    %rcx, %rax
    jg      .Lp2_jnext
    movq    %rax, %r8

    leaq    (%rbx, %r8, 8), %rax
    vmovsd  (%rax), %xmm2
    leaq    (%r11, %r8, 8), %rax
    vmovsd  (%rax), %xmm3
    leaq    (%r12, %r8, 8), %rax
    vmovsd  (%rax), %xmm4
    leaq    (%r13, %r8, 8), %rax
    vmovsd  (%rax), %xmm5
    leaq    (%r14, %r8, 8), %rax
    vmovsd  (%rax), %xmm6
    leaq    (%rbx, %r8, 8), %rax
    subq    $8, %rax
    vmovsd  (%rax), %xmm7
    leaq    (%rbx, %r8, 8), %rax
    addq    $8, %rax
    vmovsd  (%rax), %xmm1

    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    movq    $0x3FC0000000000000, %rax
    vmovsd  %rax, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    movq    $0x3FD0000000000000, %rax
    vmovsd  %rax, %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    leaq    (%r10, %r8, 8), %rax
    vmovsd  %xmm3, (%rax)

    addq    $1, %rax
    jmp     .Lp2_k

.Lp2_jnext:
    addq    $1, %rax
    jmp     .Lp2_j

.Lp2_inext:
    addq    $1, %rax
    jmp     .Lp2_i

.Lp2_done:
    decq    %r12
    jmp     .Ltstep

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
