    .text
    .globl prefix_sum
prefix_sum:
    # System V: rdi = n, rsi = a, rdx = out
    # out_i = sum_{j=0}^{i} a_j

    testq   %rdi, %rdi
    jle     .Ldone                      # n <= 0

    xorl    %eax, %eax                  # running scalar sum = 0
    xorl    %r8d, %r8d                  # index i = 0

    # Check if we can do vector processing (n >= 4)
    cmpq    $4, %rdi
    jl      .Lscalar                    # n < 4 -> scalar

    # Vector loop: process 4 longs at a time
    movq    %rdi, %rcx
    shrq    $2, %rcx                    # number of 4-long chunks = n/4

    vpxor   %ymm0, %ymm0, %ymm0         # ymm0 = running partial sums for current block

.Lvector_loop:
    vmovdqu (%rsi,%r8,8), %ymm1         # load a[i..i+3]
    vpaddq  %ymm1, %ymm0, %ymm0         # add to partial sums
    # Now ymm0 has partial sums within this block: lane0=a[i], lane1=a[i]+a[i+1], lane2=..., lane3=total block sum
    # We need to add the scalar running sum to each lane and store
    movq    %rax, %r9                   # r9 = scalar sum before this block
    vmovq   %xmm0, %r10                 # r10 = lane0 (a[i])
    addq    %r9, %r10
    movq    %r10, (%rdx,%r8,8)          # out[i] = r9 + a[i]
    vpextrq $1, %xmm0, %r10             # r10 = lane1 (a[i]+a[i+1])
    addq    %r9, %r10
    movq    %r10, 8(%rdx,%r8,8)         # out[i+1] = r9 + a[i]+a[i+1]
    vpextrq $2, %xmm0, %r10             # r10 = lane2
    addq    %r9, %r10
    movq    %r10, 16(%rdx,%r8,8)        # out[i+2]
    vpextrq $3, %xmm0, %r10             # r10 = lane3 = block total
    addq    %r9, %r10
    movq    %r10, 24(%rdx,%r8,8)        # out[i+3]

    # Update scalar running sum: add block total (lane3 of ymm0)
    vpextrq $3, %xmm0, %r10
    addq    %r10, %rax

    addq    $4, %r8
    decq    %rcx
    jnz     .Lvector_loop

    # Handle remainder (n % 4)
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Ldone

.Lremainder_loop:
    movq    (%rsi,%r8,8), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    decq    %rcx
    jnz     .Lremainder_loop

    jmp     .Ldone

.Lscalar:
    # n < 4, simple scalar
.Lscalar_loop:
    movq    (%rsi,%r8,8), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %r8, %rdi
    jg      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
