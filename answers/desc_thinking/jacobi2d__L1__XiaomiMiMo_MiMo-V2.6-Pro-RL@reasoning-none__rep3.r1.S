    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save arguments
    movq    %rdi, %r10        # tsteps
    movq    %rsi, %r11        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Check if n < 3
    cmpq    $3, %r11
    jl      .Lend

    # Precompute 8*n (row stride in bytes)
    movq    %r11, %r15
    salq    $3, %r15

    # Broadcast 0.2 into xmm0
    movq    $0x3FC999999999999A, %rax
    movq    %rax, %xmm0
    shufpd  $0, %xmm0, %xmm0

.Ltstep_loop:
    testq   %r10, %r10
    jz      .Lend

    # --- Phase 1: B = f(A) ---
    # r12 = source (A), r13 = dest (B)

    movq    %r15, %r8             # r8 = row offset (starts at 8*n for i=1)
    movq    %r11, %r9
    subq    $2, %r9               # r9 = number of interior rows (n-2)

.Lp1_rowloop:
    # Get row pointers
    lea     (%r12,%r8), %rsi      # rsi = &src[i][0]
    lea     (%r13,%r8), %rdi      # rdi = &dst[i][0]
    movq    %rsi, %rbx
    subq    %r15, %rbx            # rbx = &src[i-1][0]
    movq    %rsi, %r14
    addq    %r15, %r14            # r14 = &src[i+1][0]

    movq    %r11, %rcx
    subq    $2, %rcx              # rcx = n-2 (columns)

    xorq    %rax, %rax            # rax = 0 (byte offset for columns)

    cmpq    $2, %rcx
    jl      .Lp1_tail

.Lp1_vecloop:
    # Column j (byte offset = rax)
    # We compute sums for j and j+1

    # Row i-1
    lea     8(%rbx,%rax,8), %rdx
    movupd  -8(%rdx), %xmm2       # (j-1, j)
    movupd  8(%rdx), %xmm3        # (j+1, j+2)
    shufpd  $1, %xmm2, %xmm3, %xmm4  # (j, j+1)
    addpd   %xmm3, %xmm2
    addpd   %xmm4, %xmm2

    # Row i
    lea     8(%rsi,%rax,8), %rdx
    movupd  -8(%rdx), %xmm5
    movupd  8(%rdx), %xmm6
    shufpd  $1, %xmm5, %xmm6, %xmm7  # (j, j+1)
    addpd   %xmm6, %xmm5
    addpd   %xmm7, %xmm5
    addpd   %xmm5, %xmm2

    # Row i+1
    lea     8(%r14,%rax,8), %rdx
    movupd  -8(%rdx), %xmm8
    movupd  8(%rdx), %xmm9
    shufpd  $1, %xmm8, %xmm9, %xmm10 # (j, j+1)
    addpd   %xmm9, %xmm8
    addpd   %xmm10, %xmm8
    addpd   %xmm8, %xmm2

    # Multiply by 0.2 and store
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, 8(%rdi,%rax,8)

    addq    $2, %rax
    subq    $2, %rcx
    jg      .Lp1_vecloop

    # Check if we have exactly 0 remaining (done) or 1 remaining (tail)
    testq   %rcx, %rcx
    jz      .Lp1_rownext

.Lp1_tail:
    # Scalar tail (1 element)
    # Column j
    lea     8(%rbx,%rax,8), %rdx
    movsd   -8(%rdx), %xmm2       # j-1
    addsd   (%rdx), %xmm2         # j
    addsd   8(%rdx), %xmm2        # j+1

    lea     8(%rsi,%rax,8), %rdx
    movsd   -8(%rdx), %xmm3
    addsd   (%rdx), %xmm3
    addsd   8(%rdx), %xmm3
    addsd   %xmm3, %xmm2

    lea     8(%r14,%rax,8), %rdx
    movsd   -8(%rdx), %xmm3
    addsd   (%rdx), %xmm3
    addsd   8(%rdx), %xmm3
    addsd   %xmm3, %xmm2

    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%rdi,%rax,8)

.Lp1_rownext:
    addq    %r15, %r8
    decq    %r9
    jnz     .Lp1_rowloop

    # --- Phase 2: A = f(B) ---
    # Swap r12 and r13 so that r12 = source (B), r13 = dest (A)
    xchgq   %r12, %r13

    # Repeat the same loop structure
    movq    %r15, %r8
    movq    %r11, %r9
    subq    $2, %r9

.Lp2_rowloop:
    lea     (%r12,%r8), %rsi
    lea     (%r13,%r8), %rdi
    movq    %rsi, %rbx
    subq    %r15, %rbx
    movq    %rsi, %r14
    addq    %r15, %r14

    movq    %r11, %rcx
    subq    $2, %rcx

    xorq    %rax, %rax

    cmpq    $2, %rcx
    jl      .Lp2_tail

.Lp2_vecloop:
    lea     8(%rbx,%rax,8), %rdx
    movupd  -8(%rdx), %xmm2
    movupd  8(%rdx), %xmm3
    shufpd  $1, %xmm2, %xmm3, %xmm4
    addpd   %xmm3, %xmm2
    addpd   %xmm4, %xmm2

    lea     8(%rsi,%rax,8), %rdx
    movupd  -8(%rdx), %xmm5
    movupd  8(%rdx), %xmm6
    shufpd  $1, %xmm5, %xmm6, %xmm7
    addpd   %xmm6, %xmm5
    addpd   %xmm7, %xmm5
    addpd   %xmm5, %xmm2

    lea     8(%r14,%rax,8), %rdx
    movupd  -8(%rdx), %xmm8
    movupd  8(%rdx), %xmm9
    shufpd  $1, %xmm8, %xmm9, %xmm10
    addpd   %xmm9, %xmm8
    addpd   %xmm10, %xmm8
    addpd   %xmm8, %xmm2

    mulpd   %xmm0, %xmm2
    movupd  %xmm2, 8(%rdi,%rax,8)

    addq    $2, %rax
    subq    $2, %rcx
    jg      .Lp2_vecloop

    testq   %rcx, %rcx
    jz      .Lp2_rownext

.Lp2_tail:
    lea     8(%rbx,%rax,8), %rdx
    movsd   -8(%rdx), %xmm2
    addsd   (%rdx), %xmm2
    addsd   8(%rdx), %xmm2

    lea     8(%rsi,%rax,8), %rdx
    movsd   -8(%rdx), %xmm3
    addsd   (%rdx), %xmm3
    addsd   8(%rdx), %xmm3
    addsd   %xmm3, %xmm2

    lea     8(%r14,%rax,8), %rdx
    movsd   -8(%rdx), %xmm3
    addsd   (%rdx), %xmm3
    addsd   8(%rdx), %xmm3
    addsd   %xmm3, %xmm2

    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%rdi,%rax,8)

.Lp2_rownext:
    addq    %r15, %r8
    decq    %r9
    jnz     .Lp2_rowloop

    # Swap back so r12=A, r13=B for next timestep
    xchgq   %r12, %r13

    decq    %r10
    jnz     .Ltstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .end
