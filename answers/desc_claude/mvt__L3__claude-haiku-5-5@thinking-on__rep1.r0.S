# mvt.S - x1 += A*y_1 ; x2 += A^T*y_2  (row-major n x n matrix A)
# System V AMD64 ABI, GNU as, AT&T syntax. Uses AVX (no FMA, no AVX-512).
#
# Register allocation (callee-saved registers are preserved with push/pop):
#   r12 = n
#   rbx = x1
#   rbp = x2
#   r13 = y_1
#   r14 = y_2
#   r15 = A
#   r8  = n & ~3 (vector loop limit)
#   r9  = pointer to current row of A
#   r10 = outer index
#   r11 = inner index

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        test    %rdi, %rdi
        jle     .Lret_early

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # n
        mov     %rsi, %rbx              # x1
        mov     %rdx, %rbp              # x2
        mov     %rcx, %r13              # y_1
        mov     %r8,  %r14              # y_2
        mov     %r9,  %r15              # A

        mov     %r12, %r8
        and     $-4, %r8                # vector limit = n rounded down to multiple of 4

        # ---------------------------------------------------------------
        # Phase 1: x1[i] += sum_j A[i*n+j] * y_1[j]   (row-wise dot products)
        # ---------------------------------------------------------------
        xor     %r10, %r10             # i = 0
        mov     %r15, %r9              # row pointer = A

.L1_outer:
        vxorpd  %xmm0, %xmm0, %xmm0    # ymm0 accumulator = 0
        xor     %r11, %r11             # j = 0

.L1_vec:
        cmp     %r8, %r11
        jae     .L1_hred
        vmovupd (%r9,%r11,8), %ymm1
        vmulpd  (%r13,%r11,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %r11
        jmp     .L1_vec

.L1_hred:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = horizontal sum

.L1_tail:
        cmp     %r12, %r11
        jae     .L1_store
        vmovsd  (%r9,%r11,8), %xmm1
        vmulsd  (%r13,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $1, %r11
        jmp     .L1_tail

.L1_store:
        vaddsd  (%rbx,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%r10,8)
        lea     (%r9,%r12,8), %r9      # next row of A
        add     $1, %r10
        cmp     %r12, %r10
        jb      .L1_outer

        # ---------------------------------------------------------------
        # Phase 2: x2[i] += sum_j A[j*n+i] * y_2[j]
        # Done as axpy over rows of A: x2[0..n) += y_2[j] * A[j, 0..n)
        # ---------------------------------------------------------------
        xor     %r10, %r10             # j = 0
        mov     %r15, %r9              # row pointer = A

.L2_outer:
        vbroadcastsd (%r14,%r10,8), %ymm3   # ymm3 = y_2[j] (all lanes)
        xor     %r11, %r11             # i = 0

.L2_vec:
        cmp     %r8, %r11
        jae     .L2_tail
        vmovupd (%r9,%r11,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%rbp,%r11,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rbp,%r11,8)
        add     $4, %r11
        jmp     .L2_vec

.L2_tail:
        cmp     %r12, %r11
        jae     .L2_next
        vmovsd  (%r14,%r10,8), %xmm3   # y_2[j]
        vmovsd  (%r9,%r11,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%rbp,%r11,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rbp,%r11,8)
        add     $1, %r11
        jmp     .L2_tail

.L2_next:
        lea     (%r9,%r12,8), %r9      # next row of A
        add     $1, %r10
        cmp     %r12, %r10
        jb      .L2_outer

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

.Lret_early:
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
