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
    andq    $~3, %rcx       # rcx = n_aligned (number of elements to zero in groups of 4)
    shrq    $2, %rcx        # rcx = num_ymm = n_aligned/4

    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rax, %rdi      # rdi = ptr to y, will advance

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
    movq    %r12, %rcx      # rcx = m (row counter)

.Lrowloop:
    testq   %rcx, %rcx
    je      .Lend

    # --- 2a: compute dot product of current row of A with x ---
    # Current row of A starts at r14, length n (r13)
    movq    %r13, %rdx
    andq    $~3, %rdx       # rdx = n_aligned
    shrq    $2, %rdx        # rdx = num_ymm for dot product

    # Set up accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # Pointers for dot product
    movq    %r14, %rdi      # rdi = ptr to A row
    movq    %r15, %rsi      # rsi = ptr to x
    movq    %rdx, %r8       # r8 = loop count

.Ldpvec:
    testq   %r8, %r8
    je      .Ldptail
    vmovapd 0(%rdi), %ymm4
    vmovapd 0(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm0, %ymm0

    vmovapd 32(%rdi), %ymm4
    vmovapd 32(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1

    vmovapd 64(%rdi), %ymm4
    vmovapd 64(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    vmovapd 96(%rdi), %ymm4
    vmovapd 96(%rsi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    addq    $128, %rdi
    addq    $128, %rsi
    decq    %r8
    jmp     .Ldpvec

.Ldptail:
    # Handle remaining n % 4 elements
    movq    %r13, %rcx
    andq    $3, %rcx

    # Sum the four accumulators into xmm0
    vextractf128 $1, %ymm0, %xmm0
    vextractf128 $0, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1

    vextractf128 $1, %ymm1, %xmm0
    vextractf128 $0, %ymm1, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2

    vextractf128 $1, %ymm2, %xmm0
    vextractf128 $0, %ymm2, %xmm3
    vaddpd  %xmm0, %xmm3, %xmm3

    vextractf128 $1, %ymm3, %xmm0
    vextractf128 $0, %ymm3, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm4

    # Now xmm1, xmm2, xmm3, xmm4 each have a 128-bit partial sum
    vaddpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm4, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1

    # Horizontal add within xmm1
    movhlps %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # Store to tmp[i]
    movsd   %xmm1, 0(%rbx)

    # --- 2b: rank-1 update: y[j] += A[i][j] * tmp[i] ---
    # Load tmp[i] and broadcast to ymm
    vbroadcastsd 0(%rbx), %ymm0

    # Pointers: r14 = A row start, rax = y start
    movq    %r14, %rdi      # rdi = ptr to A row
    movq    %rax, %rsi      # rsi = ptr to y

    # Reload n_aligned/4
    movq    %r13, %rdx
    andq    $~3, %rdx
    shrq    $2, %rdx        # rdx = num_ymm

.Luvec:
    testq   %rdx, %rdx
    je      .Lutail
    # y[0..3] += A[0..3] * tmp[i]
    vmovapd 0(%rdi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  0(%rsi), %ymm1, %ymm1
    vmovapd %ymm1, 0(%rsi)

    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rdx
    jmp     .Luvec

.Lutail:
    movq    %r13, %rcx
    andq    $3, %rcx
    # rdi = A row + n_aligned*8
    # rsi = y + n_aligned*8
    # Extract low double of ymm0 for scalar use
    vextractf128 $0, %ymm0, %xmm0

.Lutl:
    testq   %rcx, %rcx
    je      .Lrowend
    # y[j] += A[j] * tmp[i]
    vmulsd  0(%rdi), %xmm0, %xmm1
    vaddsd  0(%rsi), %xmm1, %xmm1
    movsd   %xmm1, 0(%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lutl

.Lrowend:
    # Advance pointers for next row
    # A advances by n*8
    imulq   %r13, %rax
    salq    $3, %rax        # rax = n * 8
    addq    %rax, %r14      # r14 = next row of A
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
