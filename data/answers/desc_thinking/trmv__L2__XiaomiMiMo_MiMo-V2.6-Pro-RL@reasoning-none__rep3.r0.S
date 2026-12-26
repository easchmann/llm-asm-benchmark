    .text
    .globl trmv
    .type trmv, @function
trmv:
    # System V args:
    #   rdi = n
    #   rsi = L
    #   rdx = x
    #   rcx = y

    # Percentages used later
    # rax = n (kept throughout)

    movq    %rdi, %rax             # rax = n

    xorl    %r8d, %r8d             # i = 0
    vxorpd  %ymm15, %ymm15, %ymm15  # zero vector

    # Zero y[ min(i+4, n) ... n ) first? No: we fill y entries as we go.
    # Actually we'll just compute per row.

.Lrow_loop:
    # i (r8d)

    # Zero a 4-wide accumulator ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    # ---------------------------------------------------------------
    # Part 1: process j = 0 .. i-1 in groups of 4 (full dot with x)
    # On each iteration we also compute 4 y-values simultaneously? No,
    # trmv needs one dot product per row. Keep it simple & vectorized:
    # for each row we compute a vectorized dot product of the row with x.
    # ---------------------------------------------------------------

    # Row pointer: L + i*n*8 + i*8  (start at diagonal)
    # Full row length from j=0 : index i*n
    movq    %r8, %r10               # r10 = i
    imulq   %rax, %r10              # r10 = i*n

    # nrows left are i+1..?
    # For the general part j=0..i-1, but we want a full dot product for
    # the entire row j=0..i. Since we ignore upper triangle anyway, just
    # compute sum_{j=0..i} L[i,j]*x[j].

    # Compute number of doubles in row portion: i+1
    movq    %r8, %r9                # r9 = i
    addq    $1, %r9                 # r9 = i+1 = number of column elements

    # r11 = pointer to L[i,0] = L + (i*n)*8
    leaq    (%rsi, %r10, 8), %r11   # r11 = &L[i,0]
    # r12 = pointer to x[0]
    movq    %rdx, %r12
    # r13 = count
    movq    %r9, %r13

    # r9d = remaining
    # Use AVX to do 4 at a time
.Lvec_loop:
    cmpq    $4, %r13
    jb      .Lvec_tail

    vmovupd (%r11), %ymm1           # L[i..i+3]
    vmovupd (%r12), %ymm2           # x[..]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $32, %r11
    addq    $32, %r12
    subq    $4, %r13
    jmp     .Lvec_loop

.Lvec_tail:
    # Finish with any remaining 1..3 elements using scalar
    vxorpd  %xmm4, %xmm4, %xmm4
.Ltail_loop:
    testq   %r13, %r13
    jz      .Ltail_done

    vmovsd  (%r11), %xmm5
    vmovsd  (%r12), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4

    addq    $8, %r11
    addq    $8, %r12
    subq    $1, %r13
    jmp     .Ltail_loop

.Ltail_done:
    # Horizontal sum ymm0 to ymm8
    vextractf128 $1, %ymm0, %xmm9
    vaddpd  %xmm9, %xmm0, %xmm0     # low 2 sums
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum
    vaddsd  %xmm4, %xmm0, %xmm8     # add tail scalar sum

    # Store to y[i]
    vmovsd  %xmm8, (%rcx, %r8, 8)

    addq    $1, %r8
    cmpq    %rax, %r8
    jb      .Lrow_loop

    vzeroupper
    ret

    .size trmv, .-trmv
