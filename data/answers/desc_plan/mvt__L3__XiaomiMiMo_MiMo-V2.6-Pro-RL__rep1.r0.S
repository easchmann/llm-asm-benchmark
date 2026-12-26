    .text
    .p2align 4
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    movq    %r9, %rbx           # A base (survives both passes)
    movq    %rdi, %r12
    shrq    $2, %r12            # n4 = n >> 2
    movq    %rdi, %r13
    andq    $3, %r13            # t  = n & 3

    # ------------------------------------------------------------------
    # Pass 1:  x1[i] += A[i*n + 0 .. n-1] * y_1[0 .. n-1]
    # ------------------------------------------------------------------
    movq    %rdi, %r11          # row counter = n (n >= 1)
.Lp1_row:
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulators 0 and 1 (4 lanes each)
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rcx, %r10          # y_1 cursor restarts at the base of y_1

    movq    %rdi, %rax
    shrq    $3, %rax            # c8 = n >> 3  (groups of 8 doubles)
    testq   %rax, %rax
    jz      .Lp1_res
.Lp1_8:
    vmovupd (%r9), %ymm2        # A[j .. j+3]
    vmovupd 32(%r9), %ymm3      # A[j+4 .. j+7]
    vmovupd (%r10), %ymm4       # y_1[j .. j+3]
    vmovupd 32(%r10), %ymm5     # y_1[j+4 .. j+7]
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %r9
    addq    $64, %r10
    decq    %rax
    jnz     .Lp1_8

.Lp1_res:                       # one residual group of 4, if (n4 & 1)
    testb   $1, %r12b
    jz      .Lp1_tail
    vmovupd (%r9), %ymm2
    vmovupd (%r10), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %r10

.Lp1_tail:                      # scalar tail, n & 3 elements
    vxorpd  %xmm6, %xmm6, %xmm6
    movq    %r13, %rax
    testq   %rax, %rax
    jz      .Lp1_red
.Lp1_s:
    vmovsd  (%r9), %xmm5        # A[j]
    vmulsd  (%r10), %xmm5, %xmm5        # * y_1[j]
    vaddsd  %xmm5, %xmm6, %xmm6
    addq    $8, %r9
    addq    $8, %r10
    decq    %rax
    jnz     .Lp1_s

.Lp1_red:                       # horizontal reduction of the row dot product
    vaddpd   %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0        # full vector sum
    vaddsd   %xmm6, %xmm0, %xmm0        # scalar tail contribution
    vaddsd   (%rsi), %xmm0, %xmm0       # + initial x1[i]
    vmovsd   %xmm0, (%rsi)
    addq     $8, %rsi                    # x1 cursor = &x1[i+1]
    decq     %r11
    jnz      .Lp1_row

    # ------------------------------------------------------------------
    # Pass 2:  x2[j] += A[i*n + j] * y_2[i]   for every row i
    # ------------------------------------------------------------------
    movq     %rbx, %r9           # A cursor restarts at the base of A
    movq     %rdi, %r11          # row counter = n
.Lp2_row:
    vbroadcastsd (%r8), %ymm0   # broadcast y_2[i] over 4 lanes
    addq     $8, %r8             # y_2 cursor = &y_2[i+1]
    movq     %rdx, %r10          # x2 cursor restarts at the base of x2

    movq     %rdi, %rax
    shrq     $3, %rax            # c8 = n >> 3  (groups of 8 doubles)
    testq    %rax, %rax
    jz       .Lp2_res
.Lp2_8:
    vmovupd  (%r9), %ymm1
    vmovupd  (%r10), %ymm3
    vmulpd   %ymm0, %ymm1, %ymm1
    vaddpd   %ymm3, %ymm1, %ymm1
    vmovupd  %ymm1, (%r10)

    vmovupd  32(%r9), %ymm2
    vmovupd  32(%r10), %ymm4
    vmulpd   %ymm0, %ymm2, %ymm2
    vaddpd   %ymm4, %ymm2, %ymm2
    vmovupd  %ymm2, 32(%r10)

    addq     $64, %r9
    addq     $64, %r10
    decq     %rax
    jnz      .Lp2_8

.Lp2_res:                       # one residual group of 4, if (n4 & 1)
    testb    $1, %r12b
    jz       .Lp2_tail
    vmovupd  (%r9), %ymm1
    vmovupd  (%r10), %ymm2
    vmulpd   %ymm0, %ymm1, %ymm1
    vaddpd   %ymm2, %ymm1, %ymm1
    vmovupd  %ymm1, (%r10)
    addq     $32, %r9
    addq     $32, %r10

.Lp2_tail:                      # scalar tail, n & 3 elements
    movq     %r13, %rax
    testq    %rax, %rax
    jz       .Lp2_next
.Lp2_s:
    vmovsd   (%r9), %xmm1        # A[i*n + j]
    vmulsd   %xmm0, %xmm1, %xmm1 # * y_2[i]   (low lane of the broadcast)
    vaddsd   (%r10), %xmm1, %xmm1
    vmovsd   %xmm1, (%r10)
    addq     $8, %r9
    addq     $8, %r10
    decq     %rax
    jnz      .Lp2_s

.Lp2_next:
    decq     %r11
    jnz      .Lp2_row

    vzeroupper
    popq     %r13
    popq     %r12
    popq     %rbx
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
