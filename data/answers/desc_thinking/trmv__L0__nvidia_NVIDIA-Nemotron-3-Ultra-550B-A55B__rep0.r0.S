.section .text
.globl trmv
.type trmv, @function
trmv:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    test    %rdi, %rdi
    jle     .L_return          # n <= 0 (though n >= 1 per spec)

    xor     %r8, %r8           # i = 0
.L_outer_loop:
    cmp     %r8, %rdi
    jge     .L_outer_end

    # Compute address of L[i*n]
    mov     %r8, %rax
    imul    %rdi, %rax         # rax = i * n
    lea     (%rsi, %rax, 8), %rax  # rax = &L[i*n]

    # Clear accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator

    xor     %r9, %r9           # j = 0
.L_inner_loop:
    cmp     %r9, %r8
    jg      .L_inner_end       # if j > i, done with row

    # Check if 4 elements remain (j+3 <= i)
    lea     3(%r9), %r10
    cmp     %r10, %r8
    jg      .L_inner_scalar    # handle tail with scalar code

    # Vectorized: process 4 doubles
    vmovupd (%rax, %r9, 8), %ymm1      # load L[i*n + j .. j+3]
    vmovupd (%rdx, %r9, 8), %ymm2      # load x[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # multiply
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate

    add     $4, %r9
    jmp     .L_inner_loop

.L_inner_scalar:
    cmp     %r9, %r8
    jg      .L_inner_end

    movsd   (%rax, %r9, 8), %xmm1      # L[i*n + j]
    movsd   (%rdx, %r9, 8), %xmm2      # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3               # scalar accumulate

    inc     %r9
    jmp     .L_inner_scalar

.L_inner_end:
    # Horizontal sum of vector accumulator %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0        # pairwise add in each 128-bit lane
    vextractf128 $1, %ymm0, %xmm1      # extract high lane
    vaddpd  %xmm1, %xmm0, %xmm0        # add high lane to low lane
    vhaddpd %xmm0, %xmm0, %xmm0        # sum the two doubles in low lane
    vmovsd  %xmm0, %xmm1
    addsd   %xmm1, %xmm3               # add to scalar accumulator

    # Store result y[i]
    movsd   %xmm3, (%rcx, %r8, 8)

    inc     %r8
    jmp     .L_outer_loop

.L_outer_end:
.L_return:
    ret
.size trmv, .-trmv
