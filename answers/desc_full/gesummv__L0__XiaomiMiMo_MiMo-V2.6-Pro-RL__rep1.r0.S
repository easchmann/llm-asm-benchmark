#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# System V AMD64 ABI arguments:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp
#   r8   = x
#   r9   = y
#
# A, B are n x n row major; tmp, x, y have n elements.
#
# The implementation keeps the exact floating point operation order of the
# reference loop (per row the accumulation runs over j = 0 .. n-1 in order and
# only plain mulsd/addsd are used, no FMA contraction), so the results are
# bit-for-bit identical to the C code.  Performance comes from computing four
# rows at a time (independent accumulator chains) so that the scalar load /
# add pipeline of the CPU stays busy while memory streaming is preserved.
#
# Only SSE2 is used (works on every x86-64 CPU).
#

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lreturn

        movq    %rdi,  %rbx         // rbx = n
        movq    %rsi,  %rbp         // rbp = A + i*n      (row base of current block)
        movq    %rdx,  %r12         // r12 = B + i*n
        movq    %rcx,  %r13         // r13 = tmp + i
        movq    %r8,   %r15         // r15 = x
        movq    %r9,   %r14         // r14 = y + i
        xorq    %rdi,  %rdi         // rdi = i = 0

        // ------------------------------------------------------------------
        // main loop: 4 rows at a time
        // ------------------------------------------------------------------
.Lblock_loop:
        leaq    4(%rdi), %rax
        cmpq    %rbx, %rax          // i + 4 > n ?  -> fewer than 4 rows left
        ja      .Ltail_loop

        // accumulators: xmm2..xmm5 = tmp[i..i+3], xmm6..xmm9 = y[i..i+3]
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3
        xorpd   %xmm4, %xmm4
        xorpd   %xmm5, %xmm5
        xorpd   %xmm6, %xmm6
        xorpd   %xmm7, %xmm7
        xorpd   %xmm8, %xmm8
        xorpd   %xmm9, %xmm9

        leaq    (%rbp,%rbx,8), %rax      // A row i+1
        leaq    (%rax,%rbx,8), %rcx      // A row i+2
        leaq    (%rcx,%rbx,8), %rdx      // A row i+3
        leaq    (%r12,%rbx,8), %rsi      // B row i+1
        leaq    (%rsi,%rbx,8), %r9       // B row i+2
        leaq    (%r9,%rbx,8),  %r10      // B row i+3

        xorq    %r8, %r8                 // j = 0

        .p2align 4
.Linner:
        movsd   (%r15,%r8,8), %xmm10     // x[j]

        movsd   (%rbp,%r8,8), %xmm11     // A[i  ,j] * x[j] + tmp[i  ]
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm2
        movsd   (%r12,%r8,8), %xmm12     // B[i  ,j] * x[j] + y[i  ]
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm6

        movsd   (%rax,%r8,8), %xmm11     // A[i+1,j]
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm3
        movsd   (%rsi,%r8,8), %xmm12     // B[i+1,j]
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm7

        movsd   (%rcx,%r8,8), %xmm11     // A[i+2,j]
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm4
        movsd   (%r9,%r8,8), %xmm12      // B[i+2,j]
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm8

        movsd   (%rdx,%r8,8), %xmm11     // A[i+3,j]
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm5
        movsd   (%r10,%r8,8), %xmm12     // B[i+3,j]
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm9

        incq    %r8
        cmpq    %rbx, %r8
        jne     .Linner

        // store tmp[i..i+3]
        movsd   %xmm2,   0(%r13)
        movsd   %xmm3,   8(%r13)
        movsd   %xmm4,  16(%r13)
        movsd   %xmm5,  24(%r13)

        // y[i+k] = alpha * tmp[i+k] + beta * y[i+k]
        movapd  %xmm2, %xmm11
        mulsd   %xmm0, %xmm11
        movapd  %xmm6, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11,   0(%r14)

        movapd  %xmm3, %xmm11
        mulsd   %xmm0, %xmm11
        movapd  %xmm7, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11,   8(%r14)

        movapd  %xmm4, %xmm11
        mulsd   %xmm0, %xmm11
        movapd  %xmm8, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11,  16(%r14)

        movapd  %xmm5, %xmm11
        mulsd   %xmm0, %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11,  24(%r14)

        // advance to next block of 4 rows
        movq    %rbx, %rax
        shlq    $5, %rax               // n * 32 = 4 rows * n * sizeof(double)
        addq    %rax, %rbp
        addq    %rax, %r12
        addq    $32, %r13
        addq    $32, %r14
        addq    $4, %rdi
        jmp     .Lblock_loop

        // ------------------------------------------------------------------
        // tail: remaining rows (0..3 of them), one row at a time
        // ------------------------------------------------------------------
        .p2align 4
.Ltail_loop:
        cmpq    %rbx, %rdi
        jge     .Lreturn

        xorpd   %xmm2, %xmm2           // tmp accumulator
        xorpd   %xmm6, %xmm6           // y   accumulator
        xorq    %r8, %r8               // j = 0

        .p2align 4
.Ltail_j:
        movsd   (%r15,%r8,8), %xmm10   // x[j]
        movsd   (%rbp,%r8,8), %xmm11   // A[i,j]
        mulsd   %xmm10, %xmm11
        addsd   %xmm11, %xmm2
        movsd   (%r12,%r8,8), %xmm12   // B[i,j]
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm6
        incq    %r8
        cmpq    %rbx, %r8
        jne     .Ltail_j

        movsd   %xmm2, (%r13)          // tmp[i]
        movapd  %xmm2, %xmm11
        mulsd   %xmm0, %xmm11
        movapd  %xmm6, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11, (%r14)         // y[i]

        leaq    (%rbp,%rbx,8), %rbp    // next row of A
        leaq    (%r12,%rbx,8), %r12    // next row of B
        addq    $8, %r13
        addq    $8, %r14
        incq    %rdi
        jmp     .Ltail_loop

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gesummv, .-gesummv
