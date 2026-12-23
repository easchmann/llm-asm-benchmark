/*
 * atax(m, n, A, x, y, tmp)
 *
 *     y   = A^T (A x)
 *
 *   A is an m x n row-major matrix,
 *   x and y have n elements, tmp has m elements (scratch).
 *
 * Phase 1:  tmp[i] = sum_j A[i*n+j] * x[j]      i = 0 .. m-1   (dot products)
 * Phase 2:  y[j]   = sum_i A[i*n+j] * tmp[i]    j = 0 .. n-1   (AXPY)
 *
 * System V x86-64:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * No call is made to any other function; only SSE2/AVX/AVX2 is used.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 5
atax:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp

        testq   %rdi, %rdi               # defensive: nothing to do if m == 0
        jz      .Ldone

        movq    %rsi, %r15
        andq    $3, %r15
        shlq    $3, %r15                 # r15 = 8 * (n % 4)

        # ==================================================================
        #  Phase 1:  tmp[i] = A row i  .  x
        # ==================================================================
        movq    %rdx, %r10               # r10 = read pointer into A (runs over rows)
        movq    %r9,  %r12               # r12 = write pointer into tmp
        movq    %rdi, %rax               # rax = number of rows left

        .p2align 4
.Lrow1:
        leaq    (%r10,%rsi,8), %r13      # r13 = end of the current row
        movq    %rcx, %r11               # r11 = read pointer into x
        movq    %r13, %r14
        subq    %r15, %r14               # r14 = end of the vector part
        subq    $32, %r14                # r14 = end of the 2-way unrolled part

        vxorpd  %ymm0, %ymm0, %ymm0      # 8 partial sums (2 accumulators)
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm2, %xmm2, %xmm2      # accumulator for the scalar tail

        cmpq    %r14, %r10
        jae     .Lsingle1

        .p2align 4
.Lvec1:
        vmovupd (%r10), %ymm3
        vmovupd (%r11), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm3
        vmovupd 32(%r11), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        cmpq    %r14, %r10
        jb      .Lvec1

.Lsingle1:
        addq    $32, %r14                # r14 = end of the vector part
        cmpq    %r14, %r10
        jae     .Lscalar1
        vmovupd (%r10), %ymm3
        vmovupd (%r11), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11

        .p2align 4
.Lscalar1:
        cmpq    %r13, %r10
        jae     .Lsum1
        vmovsd  (%r10), %xmm3
        vmulsd  (%r11), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Lscalar1

.Lsum1:                                 # horizontal reduction of ymm0/ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
        vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [l0+l2, l1+l3, ...]
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[0] = l1+l3
        vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = total of the vector part
        vaddsd  %xmm2, %xmm0, %xmm0     # + scalar tail
        vmovsd  %xmm0, (%r12)

        addq    $8, %r12
        decq    %rax
        jnz     .Lrow1

        # ==================================================================
        #  Phase 2:  y = A^T tmp   (y += tmp[i] * A row i)
        # ==================================================================
        leaq    (%r8,%rsi,8), %r14       # r14 = end of y
        movq    %r14, %r13
        subq    %r15, %r13               # r13 = end of the vector part of y

        # ---- zero y ------------------------------------------------------
        movq    %r8, %r11                # r11 = write pointer into y
        vxorpd  %ymm0, %ymm0, %ymm0

        .p2align 4
.Lzero:
        cmpq    %r13, %r11
        jae     .Lzero_tail
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        jmp     .Lzero

.Lzero_tail:
        cmpq    %r14, %r11
        jae     .Lzero_done
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        jmp     .Lzero_tail
.Lzero_done:

        # ---- accumulate the rows ----------------------------------------
        movq    %rdx, %r10               # r10 = read pointer into A
        movq    %r9,  %r12               # r12 = read pointer into tmp
        movq    %rdi, %rax               # rax = number of rows left
        movq    %r13, %r15
        subq    $32, %r15                # r15 = end of the 2-way unrolled part

        .p2align 4
.Lrow2:
        movq    %r8, %r11                # r11 = write pointer into y
        vbroadcastsd (%r12), %ymm4       # ymm4 = tmp[i]

        cmpq    %r15, %r11
        jae     .Laxpy_single

        .p2align 4
.Laxpy:
        vmovupd (%r10), %ymm1
        vmovupd (%r11), %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        vmovupd 32(%r10), %ymm1
        vmovupd 32(%r11), %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 32(%r11)
        addq    $64, %r10
        addq    $64, %r11
        cmpq    %r15, %r11
        jb      .Laxpy

.Laxpy_single:
        cmpq    %r13, %r11
        jae     .Laxpy_tail
        vmovupd (%r10), %ymm1
        vmovupd (%r11), %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r10
        addq    $32, %r11

        .p2align 4
.Laxpy_tail:
        cmpq    %r14, %r11
        jae     .Lrow2_end
        vmovsd  (%r10), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  (%r11), %xmm1, %xmm1
        vmovsd  %xmm1, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Laxpy_tail

.Lrow2_end:
        addq    $8, %r12
        decq    %rax
        jnz     .Lrow2

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
