.globl trmv
.type trmv, @function
trmv:
    pushq   %rbx                # save callee-saved register

    movq    %rdi, %r10          # r10 = n
    leaq    (%r10,%r10,4), %r11 # r11 = n*5? Wait, we need n*8 for byte stride.
    # Actually compute stride = n * 8
    leaq    (%r10,%r10,2), %r11 # r11 = n*3? No.
    # Better: shl $3, %r10? But we need n later. Let's keep n in r10 and compute stride in r11.
    salq    $3, %r11            # r11 = n * 8 (byte stride between rows)
    # But we also need n for loop bound. We'll keep n in r10.
    # Actually we can compute stride directly: leaq (%rdi,%rdi,2), %r11; salq $3, %r11? That's n*3*8 = n*24. Wrong.
    # Let's do: movq %rdi, %r10; leaq (%r10,%r10,2), %r11; salq $3, %r11? No.
    # Simpler: movq %rdi, %r10; leaq 0(,%r10,8), %r11  # r11 = n*8
    movq    %rdi, %r10
    leaq    0(,%r10,8), %r11    # r11 = n * 8 (byte stride)

    xorq    %rbx, %rbx          # i = 0
    movq    %rsi, %r8           # row_ptr = L (start of first row)
    # rdx = x, rcx = y (keep as is)

    testq   %r10, %r10
    jle     .Lend               # n <= 0 (should not happen per spec)

.Louter_loop:
    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator
    xorq    %r9, %r9                # j = 0

    # Check if we can enter vector loop (i >= 3)
    cmpq    $3, %rbx
    jl      .Lscalar_loop_entry

    # Vector loop limit: j <= i-3
    leaq    -3(%rbx), %rax          # rax = i-3 (limit for vector loop)

.Lvector_loop:
    vmovupd (%r8,%r9,8), %ymm1      # load 4 doubles from L row
    vmovupd (%rdx,%r9,8), %ymm2     # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = row * x
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %r9                 # j += 4
    cmpq    %rax, %r9
    jle     .Lvector_loop

.Lscalar_loop_entry:
    cmpq    %rbx, %r9
    jg      .Lhorizontal_sum

.Lscalar_loop:
    vmovsd  (%r8,%r9,8), %xmm1      # load L[i,j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1  # multiply by x[j]
    vaddsd  %xmm1, %xmm3, %xmm3     # scalar accumulate
    incq    %r9
    cmpq    %rbx, %r9
    jle     .Lscalar_loop

.Lhorizontal_sum:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add low and high
    vhaddpd %xmm0, %xmm0, %xmm0     # pairwise add
    vhaddpd %xmm0, %xmm0, %xmm0     # final sum in xmm0[0]
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar remainder
    vmovsd  %xmm0, (%rcx,%rbx,8)    # store y[i]

    # Next row
    addq    %r11, %r8               # row_ptr += n*8
    incq    %rbx                    # i++
    cmpq    %r10, %rbx
    jl      .Louter_loop

.Lend:
    popq    %rbx
    ret
.size trmv, .-trmv
