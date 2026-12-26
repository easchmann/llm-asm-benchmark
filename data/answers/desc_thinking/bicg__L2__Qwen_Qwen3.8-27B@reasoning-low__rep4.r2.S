    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Arguments (System V AMD64):
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, [rsp+8] = r

    movq    %rdi, %r10          # r10 = m
    movq    %rsi, %r11          # r11 = n
    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %r13          # r13 = s base
    movq    %r8,  %r14          # r14 = q base
    movq    8(%rsp), %r15       # r15 = r base
    # %r9 = p base (unchanged)

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- Zero out s array (m doubles) ---
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r10, %rax
    shrq    $2, %rax            # rax = m/4
    movq    %r13, %rdx          # rdx = s pointer
.zero_vec:
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    decq    %rax
    jnz     .zero_vec
    movq    %r10, %rax
    andq    $3, %rax
.zero_scalar:
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rax
    jnz     .zero_scalar

    # Precompute constants
    movq    %r10, %rbx
    salq    $3, %rbx            # rbx = m * 8 (row stride in bytes)

    movq    %r10, %rdi
    shrq    $2, %rdi            # rdi = m / 4 (vector group count)

    movq    %r10, %rbp
    andq    $3, %rbp            # rbp = m % 4 (scalar remainder count)

    # Initialize outer loop
    xorl    %eax, %eax          # rax = i = 0
    movq    %r12, %rdx          # rdx = row pointer (starts at A)

.outer_loop:
    # Load r[i] and broadcast to all 4 lanes
    leaq    (%r15,%rax,8), %rcx
    vbroadcastsd (%rcx), %ymm1

    # Zero the dot-product accumulator for q[i]
    vpxor   %ymm2, %ymm2, %ymm2

    # --- Vector inner loop (processes 4 doubles per iteration) ---
    movq    %rdi, %rcx          # rcx = vec_count
    movq    %r9,  %rsi          # rsi = p pointer
    movq    %r13, %r8           # r8  = s pointer

.vec_loop:
    vmovupd (%rdx), %ymm6       # ymm6 = A[i][j..j+3]
    vmovupd (%rsi), %ymm7       # ymm7 = p[j..j+3]

    # q[i] += dot(row, p):  ymm2 += ymm6 * ymm7
    vmulpd  %ymm7, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm1, %ymm6, %ymm9
    vmovupd (%r8), %ymm10
    vaddpd  %ymm9, %ymm10, %ymm10
    vmovupd %ymm10, (%r8)

    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %r8
    decq    %rcx
    jnz     .vec_loop

    # --- Scalar inner loop (handles m % 4 remaining elements) ---
    movq    %rbp, %rcx          # rcx = scalar_count

.scalar_loop:
    movsd   (%rdx), %xmm6       # xmm6 = A[i][j]
    movsd   (%rsi), %xmm7       # xmm7 = p[j]

    # q[i] += A[i][j] * p[j]
    mulsd   %xmm6, %xmm7        # xmm7 = p[j] * A[i][j]
    addsd   %xmm7, %xmm2        # xmm2 += xmm7

    # s[j] += A[i][j] * r[i]
    mulsd   %xmm1, %xmm6        # xmm6 = A[i][j] * r[i]
    movsd   (%r8), %xmm10       # xmm10 = s[j]
    addsd   %xmm6, %xmm10       # xmm10 += xmm6
    movsd   %xmm10, (%r8)       # s[j] = xmm10

    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rcx
    jnz     .scalar_loop

    # --- Horizontal sum of ymm2 to get scalar q[i] ---
    # ymm2 = [a, b, c, d]
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [c, d]
    vaddpd       %xmm3, %xmm2, %xmm2 # xmm2 = [a+c, b+d]
    movhlps      %xmm2, %xmm3        # xmm3 = [b+d, b+d]
    addsd        %xmm3, %xmm2        # xmm2[0] = a+b+c+d

    # Store q[i]
    leaq    (%r14,%rax,8), %rcx
    movsd   %xmm2, (%rcx)

    # Advance to next row
    incq    %rax
    cmpq    %r11, %rax
    jl      .outer_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
