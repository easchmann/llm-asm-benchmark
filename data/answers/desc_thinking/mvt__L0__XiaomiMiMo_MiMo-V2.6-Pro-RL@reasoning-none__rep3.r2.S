    .text
    .globl mvt
    .type mvt, @function
mvt:
    # System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    testq %rdi, %rdi
    jle .L_epilogue

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = x1
    movq %rdx, %r13          # r13 = x2
    movq %rcx, %r14          # r14 = y_1
    movq %r8,  %r15          # r15 = y_2
    # r9 = A (base of matrix)

    imulq $8, %rbx, %rax     # rax = n * 8  (column stride in bytes)
    xorq %r11, %r11          # i = 0

.L_outer_loop:
    # accumulators
    vmovsd (%r12, %r11, 8), %xmm0    # s1 = x1[i]
    vmovsd (%r13, %r11, 8), %xmm1    # s2 = x2[i]

    # row pointer: &A[i*n]
    imulq %rbx, %r11, %rsi           # rsi = i*n
    leaq (%r9, %rsi, 8), %rbp        # rbp = &A[i*n]
    # NOTE: rbp is not used as frame pointer here.

    # column pointer: &A[i] (element (0,i))
    leaq (%r9, %r11, 8), %rdx        # rdx = &A[i]
    # r9 / r11 / rbx / rax must be preserved across inner loop.

    movq %r14, %rcx                  # rcx = y_1 (moving)
    movq %r15, %r8                   # r8  = y_2 (moving)

    movq %rbx, %r10                  # j counter = n

    cmpq $4, %rcx                    # dummy to keep # prefix style (no-op)
    cmpq $4, %r10
    jl .L_inner_scalar

.L_inner_vec4:
    # ---- Row part (A[i][j], j=0..3) : vectorized dot of 4 doubles ----
    vmovupd (%rbp), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2       # 4 products

    # horizontal sum of 4 doubles -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    # ---- Column part (A[j][i], j=0..3) : scalar, stride = n ----
    # j
    vmovsd (%rdx), %xmm3
    vmulsd (%r8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    # j+1
    vmovsd (%rdx, %rax), %xmm3
    vmulsd 8(%r8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    # j+2
    vmovsd (%rdx, %rax, 2), %xmm3
    vmulsd 16(%r8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    # j+3 : addr = rdx + 3*rax = rdx + rax + rax*2
    leaq (%rdx, %rax), %rsi_temp_placeholder # will be replaced
    # -> use rdi as scratch for j+3 address (rdi is free: n is in rbx)
    pushq %rdi                       # keep original n (already in rbx) — but we cannot pop mid-loop safely
    # Instead of push/pop per iteration, use a dedicated scratch register
    # saved once before the outer loop.
    
    # -- reconstruct: use r11 as scratch is unsafe (i). Use r12/r13? unsafe.
    # So precompute 3*rax once outside loops and keep it in a saved register.

    # (see revised code below — this placeholder block is not used)

