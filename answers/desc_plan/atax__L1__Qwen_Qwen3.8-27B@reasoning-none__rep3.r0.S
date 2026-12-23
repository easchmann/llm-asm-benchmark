    .text
    .globl atax
    .p2align 4

atax:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %rax      # rax = y
    movq    %r9,  %rbx      # rbx = tmp

    testq   %r13, %r13
    je      .Lend

    # ---- Phase 1: zero y ----
    movq    %r13, %rcx
    shrq    $2, %rcx
    shlq    $2, %rcx          # rcx = n_aligned
    shrq    $2, %rcx          # rcx = num_ymm = n_aligned/4

    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rax, %rdi        # rdi = ptr to y, will advance

.Lzvec:
    testq   %rcx, %rcx
    je      .Lztail
    vmovapd %ymm0, 0(%rdi)
    addq    $32, %rdi
    decq    %rcx
    jmp     .Lzvec

.Lztail:
    movq    %r13, %rcx
    andq    $3, %rcx
.Lztl:
    testq   %rcx, %rcx
    je      .Lp1done
    movsd   %xmm0, 0(%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lztl

.Lp1done:
    # rdi = y + n*8 (end of y). rax still = start of y.

    # ---- Phase 2: row loop ----
    # r14 = A, we'll advance it by n*8 each row
    # rbx = tmp, we'll store tmp[i] at rbx and advance
    movq    %r12, %rcx        # rcx = m (row counter)

.Lrowloop:
    testq   %rcx, %rcx
    je      .Lend

    # --- 2a: compute dot product of current row of A with x ---
    # Current row of A starts at r14, length n (r13)
    # Compute n_aligned for this row
    movq    %r13, %rdx
    shrq    $2, %rdx
    shlq    $2, %rdx          # rdx = n_aligned
    shrq    $2, %rdx          # rdx = num_ymm for dot product

    # Set up accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # Pointers for dot product
    movq    %r14, %rdi        # rdi = ptr to A row
    movq    %r15, %rsi        # rsi = ptr to x
    movq    %rdx, %r8         # r8 = loop count

.Ldpvec:
    testq   %r8, %r8
    je      .Ldptail
    vmulpd  0(%rdi), 0(%rsi), %ymm0
    vfmadd231pd 32(%rdi), 32(%rsi), %ymm0
    vmulpd  64(%rdi), 64(%rsi), %ymm1
    vfmadd231pd 96(%rdi), 96(%rsi), %ymm1
    vmulpd  128(%rdi), 128(%rsi), %ymm2
    vfmadd231pd 160(%rdi), 160(%rsi), %ymm2
    vmulpd  192(%rdi), 192(%rsi), %ymm3
    vfmadd231pd 224(%rdi), 224(%rsi), %ymm3
    addq    $256, %rdi
    addq    $256, %rsi
    decq    %r8
    jmp     .Ldpvec

.Ldptail:
    # Handle remaining n % 4 elements
    movq    %r13, %rcx
    andq    $3, %rcx
    vextractf128 $0, %ymm0, %xmm0
    vextractf128 $0, %ymm1, %xmm1
    vextractf128 $0, %ymm2, %xmm2
    vextractf128 $0, %ymm3, %xmm3
    # Now xmm0-3 have the low 128 bits of each accumulator
    # Add them together
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    # Horizontal add within xmm0
    movhlps %xmm1, %xmm0      # xmm1 = high double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store to tmp[i]
    movq    %rbx, %rdx
    movsd   %xmm0, 0(%rdx)

    # --- 2b: rank-1 update: y[j] += A[i][j] * tmp[i] ---
    # Load tmp[i] into a scalar and broadcast
    # tmp[i] is at rbx
    movsd   0(%rbx), %xmm0
    vbroadcastsd 0(%rbx), %ymm0   # ymm0 = broadcast of tmp[i]

    # Pointers: r14 = A row start, rax = y start
    movq    %r14, %rdi        # rdi = ptr to A row
    movq    %rax, %rsi        # rsi = ptr to y

    # Reload n_aligned/4
    movq    %r13, %rdx
    shrq    $2, %rdx
    shlq    $2, %rdx
    shrq    $2, %rdx          # rdx = num_ymm

.Luvec:
    testq   %rdx, %rdx
    je      .Lutail
    # y[0..3] += A[0..3] * tmp[i]
    vmulpd  %ymm0, 0(%rdi), %ymm1
    vaddpd  0(%rsi), %ymm1, %ymm1
    vmovapd %ymm1, 0(%rsi)
    # y[4..7] += A[4..7] * tmp[i]
    vmulpd  %ymm0, 32(%rdi), %ymm1
    vaddpd  32(%rsi), %ymm1, %ymm1
    vmovapd %ymm1, 32(%rsi)
    addq    $64, %rdi
    addq    $64, %rsi
    decq    %rdx
    jmp     .Luvec

.Lutail:
    movq    %r13, %rcx
    andq    $3, %rcx
    # rdi = A row + n_aligned*8
    # rsi = y + n_aligned*8
.Lutl:
    testq   %rcx, %rcx
    je      .Lrowend
    # y[j] += A[j] * tmp[i]
    # xmm0 still has broadcast of tmp[i] (scalar in low double)
    mulsd   0(%rdi), %xmm0
    addsd   0(%rsi), %xmm0
    movsd   %xmm0, 0(%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lutl

.Lrowend:
    # Advance pointers for next row
    # A advances by n*8
    imulq   %r13, %rax
    salq    %rax, 3           # rax = n * 8
    addq    %rax, %r14        # r14 = next row of A
    # tmp advances by 8
    addq    $8, %rbx
    # Decrement row counter
    decq    %rcx
    jmp     .Lrowloop

.Lend:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
