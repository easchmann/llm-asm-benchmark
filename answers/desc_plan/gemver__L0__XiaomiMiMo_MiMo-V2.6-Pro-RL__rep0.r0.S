# gemver -- x86-64 AVX2 implementation (Linux, System V AMD64 ABI)
#
#   A is n x n, row major: element (i,j) is A[i*n+j]
#
#   for i,j: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
#   for i,j: x[i]   += beta * A[j,i] * y[j]
#   for i:   x[i]   += z[i]
#   for i,j: w[i]   += alpha * A[i,j] * x[j]
#
# Entry state:
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta
#   %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
#   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
#
# No function calls are made, so every register is available; the
# callee-saved ones are saved/restored as usual.
#
# Persistent registers:
#   %rbp  = n                 %r15 = 8*n (byte stride of one A row)
#   %r14  = A                 %r13 = x
#   %rbx  = y
#   %ymm12 = broadcast alpha  %ymm13 = broadcast beta
#
# Blocks of four 64-bit elements are processed with 256-bit packed
# operations (VEX/AVX2); scalar tails cover the remaining elements.

    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp                 # rbp = n
    movq    %rdi, %r15
    salq    $3, %r15                   # r15 = 8*n  (row stride of A, bytes)
    movq    %rsi, %r14                 # r14 = A
    # after six pushes the stack arguments moved by 48 bytes
    movq    64(%rsp), %r13             # r13 = x
    movq    72(%rsp), %rbx             # rbx = y

    vbroadcastsd %xmm0, %ymm12         # ymm12 = alpha in every lane
    vbroadcastsd %xmm1, %ymm13         # ymm13 = beta  in every lane

# ---------------------------------------------------------------------------
# Pass 1:  A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
# (all streams are row oriented: A rows, v1, v2 are contiguous)
# ---------------------------------------------------------------------------
    movq    %rbp, %rax                 # rows left
    movq    %r14, %r10                 # base of the current row of A
.L1_row:
    vbroadcastsd (%rdx), %ymm10        # ymm10 = u1[i]
    vbroadcastsd (%r8),  %ymm11        # ymm11 = u2[i]
    movq    %r10, %rsi                 # walk inside the row of A
    movq    %rcx, %r11                 # walk over v1
    movq    %r9,  %r12                 # walk over v2 (w is only needed in pass 4)
    movq    %rbp, %rdi
    sarq    $2, %rdi                   # n/4 blocks of four columns
    testq   %rdi, %rdi
    je      .L1_tail
.L1_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  (%r11), %ymm10, %ymm8      # u1[i]*v1[j..j+3]
    vmulpd  (%r12), %ymm11, %ymm9      # u2[i]*v2[j..j+3]
    vaddpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    addq    $32, %r11
    addq    $32, %r12
    decq    %rdi
    jne     .L1_vec
.L1_tail:
    movq    %rbp, %rdi
    andq    $3, %rdi                   # n & 3 columns left
    je      .L1_next
.L1_s:
    vmovsd  (%rsi), %xmm0
    vmulsd  (%r11), %xmm10, %xmm8
    vmulsd  (%r12), %xmm11, %xmm9
    vaddsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    addq    $8, %r11
    addq    $8, %r12
    decq    %rdi
    jne     .L1_s
.L1_next:
    addq    $8, %rdx                   # u1[i+1]
    addq    $8, %r8                    # u2[i+1]
    addq    %r15, %r10                 # next row of A
    decq    %rax
    jne     .L1_row

# ---------------------------------------------------------------------------
# Pass 2:  x[i] += beta * A[j,i] * y[j]
#
# A is walked down its columns by the source loop, so the loops are crossed
# and x is handled in tiles of 32 consecutive indices: the whole j loop then
# streams the rows of A block by block (byte accesses are always contiguous,
# never strided inside a row).
#
#   %rcx = A + 8*i0 , %r8 = x + 8*i0 , %rsi = row walk, %rdx = y walk
#   %rdi = number of indices still to be processed in this run
# ---------------------------------------------------------------------------
    movq    %r14, %rcx
    movq    %r13, %r8
    movq    %rbp, %rdi
.L2_tile:
    cmpq    $32, %rdi
    jl      .L2_grp4
    # load x[i0 .. i0+31]
    vmovupd   0(%r8), %ymm0
    vmovupd  32(%r8), %ymm1
    vmovupd  64(%r8), %ymm2
    vmovupd  96(%r8), %ymm3
    vmovupd 128(%r8), %ymm4
    vmovupd 160(%r8), %ymm5
    vmovupd 192(%r8), %ymm6
    vmovupd 224(%r8), %ymm7
    movq    %rcx, %rsi
    movq    %rbx, %rdx
    movq    %rbp, %rax                 # j counter
.L2_j:
    vbroadcastsd (%rdx), %ymm8         # ymm8 = y[j]
    vmulpd   0(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm0, %ymm0
    vmulpd  32(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm1, %ymm1
    vmulpd  64(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm2, %ymm2
    vmulpd  96(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm3, %ymm3
    vmulpd 128(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm4, %ymm4
    vmulpd 160(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm5, %ymm5
    vmulpd 192(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm6, %ymm6
    vmulpd 224(%rsi), %ymm13, %ymm9
    vmulpd   %ymm8, %ymm9, %ymm9
    vaddpd   %ymm9, %ymm7, %ymm7
    addq    %r15, %rsi                 # next row of A
    addq    $8, %rdx                   # y[j+1]
    decq    %rax
    jne     .L2_j
    # store x[i0 .. i0+31]
    vmovupd %ymm0,   0(%r8)
    vmovupd %ymm1,  32(%r8)
    vmovupd %ymm2,  64(%r8)
    vmovupd %ymm3,  96(%r8)
    vmovupd %ymm4, 128(%r8)
    vmovupd %ymm5, 160(%r8)
    vmovupd %ymm6, 192(%r8)
    vmovupd %ymm7, 224(%r8)
    addq    $256, %rcx
    addq    $256, %r8
    subq    $32, %rdi
    jmp     .L2_tile

.L2_grp4:                              # tails: groups of four indices
    cmpq    $4, %rdi
    jl      .L2_scalar
    vmovupd (%r8), %ymm0
    movq    %rcx, %rsi
    movq    %rbx, %rdx
    movq    %rbp, %rax
.L2_g4j:
    vbroadcastsd (%rdx), %ymm8
    vmulpd  (%rsi), %ymm13, %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    addq    %r15, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .L2_g4j
    vmovupd %ymm0, (%r8)
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdi
    jmp     .L2_grp4

.L2_scalar:                            # 0 .. 3 leftover indices
    testq   %rdi, %rdi
    je      .L2_done
.L2_srow:
    vmovsd  (%r8), %xmm0
    movq    %rcx, %rsi
    movq    %rbx, %rdx
    movq    %rbp, %rax
.L2_sj:
    vmovsd  (%rsi), %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9
    vmulsd  (%rdx), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm0, %xmm0
    addq    %r15, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .L2_sj
    vmovsd  %xmm0, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdi
    jne     .L2_srow
.L2_done:

# ---------------------------------------------------------------------------
# Pass 3:  x[i] += z[i]
# ---------------------------------------------------------------------------
    movq    80(%rsp), %r11             # r11 = z (stack args shifted by 48)
    movq    %r13, %rdx                 # walk over x
    movq    %rbp, %rax
    sarq    $2, %rax
    testq   %rax, %rax
    je      .L3_tail
.L3_vec:
    vmovupd (%rdx), %ymm0
    vaddpd  (%r11), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %r11
    decq    %rax
    jne     .L3_vec
.L3_tail:
    movq    %rbp, %rax
    andq    $3, %rax
    je      .L3_done
.L3_s:
    vmovsd  (%rdx), %xmm0
    vaddsd  (%r11), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r11
    decq    %rax
    jne     .L3_s
.L3_done:

# ---------------------------------------------------------------------------
# Pass 4:  w[i] += alpha * A[i,j] * x[j]
#
# Row of A and x are both contiguous, so the dot product is streamed.
# Four independent partial sums are used per row (contributions are spread
# round-robin over them and combined at the end), which is exactly what the
# plan allows; the per-element arithmetic (alpha*A then *x then accumulate)
# keeps the C evaluation order.
#
#   %r10 = A row base, %rsi = A row walk, %rdx = x walk, %r12 = w
# ---------------------------------------------------------------------------
    movq    56(%rsp), %r12             # r12 = w
    movq    %rbp, %rax                 # rows left
    movq    %r14, %r10                 # base of the current row of A
.L4_row:
    vxorpd  %ymm14, %ymm14, %ymm14     # four partial sums
    vxorpd  %ymm15, %ymm15, %ymm15
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    movq    %r10, %rsi
    movq    %r13, %rdx
    movq    %rbp, %rdi
    sarq    $4, %rdi                   # 16 columns per iteration
    testq   %rdi, %rdi
    je      .L4_g4
.L4_vec:
    vmulpd   0(%rsi), %ymm12, %ymm9
    vmulpd   0(%rdx), %ymm9, %ymm8
    vaddpd   %ymm8, %ymm14, %ymm14
    vmulpd  32(%rsi), %ymm12, %ymm9
    vmulpd  32(%rdx), %ymm9, %ymm8
    vaddpd   %ymm8, %ymm15, %ymm15
    vmulpd  64(%rsi), %ymm12, %ymm9
    vmulpd  64(%rdx), %ymm9, %ymm8
    vaddpd   %ymm8, %ymm10, %ymm10
    vmulpd  96(%rsi), %ymm12, %ymm9
    vmulpd  96(%rdx), %ymm9, %ymm8
    vaddpd   %ymm8, %ymm11, %ymm11
    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rdi
    jne     .L4_vec
.L4_g4:                                # up to three 4-wide groups
    movq    %rbp, %rdi
    andq    $15, %rdi
    sarq    $2, %rdi
    testq   %rdi, %rdi
    je      .L4_s
.L4_g4loop:
    vmulpd  (%rsi), %ymm12, %ymm9
    vmulpd  (%rdx), %ymm9, %ymm8
    vaddpd  %ymm8, %ymm14, %ymm14
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jne     .L4_g4loop
.L4_s:                                 # n & 3 scalar columns
    movq    %rbp, %rdi
    andq    $3, %rdi
    testq   %rdi, %rdi
    je      .L4_reduce
.L4_sloop:
    vmovsd  (%rsi), %xmm9
    vmulsd  %xmm12, %xmm9, %xmm9
    vmulsd  (%rdx), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm14, %xmm14
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .L4_sloop
.L4_reduce:
    vaddpd  %ymm15, %ymm14, %ymm14
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm14, %ymm14
    vextractf128 $1, %ymm14, %xmm10    # horizontal reduction
    vaddpd  %xmm10, %xmm14, %xmm14
    vpermilpd $1, %xmm14, %xmm10
    vaddsd  %xmm10, %xmm14, %xmm14
    vmovsd  (%r12), %xmm9
    vaddsd  %xmm14, %xmm9, %xmm9
    vmovsd  %xmm9, (%r12)
    addq    $8, %r12                   # w[i+1]
    addq    %r15, %r10                 # next row of A
    decq    %rax
    jne     .L4_row

# ---------------------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
