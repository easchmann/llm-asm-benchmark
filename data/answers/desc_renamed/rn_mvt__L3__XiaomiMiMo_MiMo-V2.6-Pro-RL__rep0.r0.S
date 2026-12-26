        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
        .p2align 5
cross_accumulate:
        /*
         * System V AMD64 arguments:
         *   rdi = const double *b
         *   rsi = double       *v        (read / write)
         *   rdx = long          n
         *   rcx = const double *K        (column-major, (i,j) = K[j*n + i])
         *   r8  = double       *u        (read / write)
         *   r9  = const double *c
         *
         * For each column j of K (contiguous, length n):
         *     u[i] += K[j*n + i] * b[j]                  for all i
         *     v[j] += sum_i ( K[j*n + i] * c[i] )
         */
        test    %rdx, %rdx
        jle     .Ldone

        push    %r12
        push    %r13
        push    %r14

        mov     %rdx, %r12              # remaining columns
        mov     %rcx, %r14              # pointer to current column of K

        .p2align 5
.Lcol:
        vbroadcastsd (%rdi), %ymm0      # ymm0 = b[j] broadcast to 4 lanes
        vxorpd  %ymm9,  %ymm9,  %ymm9   # dot-product accumulators (4 lanes)
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %xmm13, %xmm13, %xmm13  # 2-element tail accumulator
        vxorpd  %xmm14, %xmm14, %xmm14  # 1-element tail accumulator
        xor     %r13d, %r13d            # i = 0

        .p2align 4
.L8:                                    # main loop: 8 elements per iteration
        lea     8(%r13), %rax
        cmp     %rdx, %rax
        ja      .Lrem4

        vmovupd  (%r14,%r13,8), %ymm5   # K[i .. i+3]
        vmovupd  32(%r14,%r13,8), %ymm6 # K[i+4 .. i+7]

        vmulpd  %ymm0, %ymm5, %ymm1
        vmulpd  %ymm0, %ymm6, %ymm2
        vaddpd  (%r8,%r13,8),  %ymm1, %ymm1
        vaddpd  32(%r8,%r13,8), %ymm2, %ymm2
        vmovupd %ymm1, (%r8,%r13,8)     # u[i .. i+3]  +=
        vmovupd %ymm2, 32(%r8,%r13,8)   # u[i+4 .. i+7] +=

        vmovupd  (%r9,%r13,8),  %ymm3   # c[i .. i+3]
        vmovupd  32(%r9,%r13,8), %ymm4  # c[i+4 .. i+7]
        vmulpd  %ymm5, %ymm3, %ymm3
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm9,  %ymm9
        vaddpd  %ymm4, %ymm10, %ymm10

        mov     %rax, %r13
        jmp     .L8

.Lrem4:                                 # at most 7 elements remain
        lea     4(%r13), %rax
        cmp     %rdx, %rax
        ja      .Lrem2

        vmovupd  (%r14,%r13,8), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm1
        vaddpd  (%r8,%r13,8), %ymm1, %ymm1
        vmovupd  %ymm1, (%r8,%r13,8)
        vmovupd  (%r9,%r13,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9
        mov     %rax, %r13

.Lrem2:                                 # at most 3 elements remain
        lea     2(%r13), %rax
        cmp     %rdx, %rax
        ja      .Lrem1

        vmovupd  (%r14,%r13,8), %xmm5
        vmulpd  %xmm0, %xmm5, %xmm1
        vaddpd  (%r8,%r13,8), %xmm1, %xmm1
        vmovupd  %xmm1, (%r8,%r13,8)
        vmovupd  (%r9,%r13,8), %xmm3
        vmulpd  %xmm5, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm13, %xmm13
        mov     %rax, %r13

.Lrem1:                                 # at most 1 element remains
        cmp     %rdx, %r13
        jae     .Lreduce

        vmovsd  (%r14,%r13,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm1
        vaddsd  (%r8,%r13,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r13,8)
        vmovsd  (%r9,%r13,8), %xmm3
        vmulsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm14, %xmm14

.Lreduce:                               # horizontal sum -> v[j] +=
        vaddpd       %ymm10, %ymm9, %ymm9
        vextractf128 $1, %ymm9, %xmm5
        vaddpd       %xmm5, %xmm9, %xmm5       # (a0+a2, a1+a3)
        vaddpd       %xmm13, %xmm5, %xmm5      # 2-wide tail
        vaddsd       %xmm14, %xmm5, %xmm5      # 1-wide tail
        vunpckhpd    %xmm5, %xmm5, %xmm6       # (hi, hi)
        vaddsd       %xmm6, %xmm5, %xmm5       # total in low lane
        vaddsd       (%rsi), %xmm5, %xmm5
        vmovsd       %xmm5, (%rsi)

        lea     (%r14,%rdx,8), %r14     # advance to next column of K (+= n*8)
        add     $8, %rdi                # next b[j]
        add     $8, %rsi                # next v[j]
        dec     %r12
        jnz     .Lcol

        pop     %r14
        pop     %r13
        pop     %r12
.Ldone:
        ret
        .size   cross_accumulate, .-cross_accumulate
