.section .text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    testq   %rdi, %rdi
    jle     .L_return          # n <= 0 (though n >= 1 per spec)

    xorq    %r8, %r8           # i = 0
.L_outer_loop:
    cmpq    %r8, %rdi
    jge     .L_outer_end       # if i >= n, done

    # Compute address of L[i*n]
    movq    %r8, %rax
    imulq   %rdi, %rax         # rax = i * n
    leaq    (%rsi, %rax, 8), %rax  # rax = &L[i*n]

    # Clear accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator

    xorq    %r9, %r9           # j = 0
.L_inner_loop:
    # Check if j > i (unsigned, since indices non-negative)
    cmpq    %r9, %r8
    ja      .L_inner_end       # if j > i, done with row

    # Check if 4 elements remain (j+3 <= i)
    leaq    3(%r9), %r10       # r10 = j + 3
    cmpq    %r10, %r8
    ja      .L_inner_scalar    # if j+3 > i, handle tail with scalar code

    # Vectorized: process 4 doubles
    vmovupd (%rax, %r9, 8), %ymm1      # load L[i*n + j .. j+3]
    vmovupd (%rdx, %r9, 8), %ymm2      # load x[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # multiply
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate

    addq    $4, %r9
    jmp     .L_inner_loop

.L_inner_scalar:
    # Check if j > i
    cmpq    %r9, %r8
    ja      .L_inner_end

    movsd   (%rax, %r9, 8), %xmm1      # L[i*n + j]
    movsd   (%rdx, %r9, 8), %xmm2      # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3               # scalar accumulate

    incq    %r9
    jmp     .L_inner_scalar

.L_inner_end:
    # Horizontal sum of vector accumulator %ymm0 (4 doubles)
    vhaddpd %ymm0, %ymm0, %ymm0        # pairwise add in each 128-bit lane
    vextractf128 $1, %ymm0, %xmm1      # extract high lane
    vaddpd  %xmm1, %xmm0, %xmm0        # add high lane to low lane
    # xmm0 now holds [total_sum, total_sum] in its low 128 bits
    addsd   %xmm0, %xmm3               # add low 64 bits to scalar accumulator

    # Store result y[i]
    movsd   %xmm3, (%rcx, %r8, 8)

    incq    %r8
    jmp     .L_outer_loop

.L_outer_end:
.L_return:
    ret
.size trmv, .-trmv
