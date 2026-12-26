# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# A and B are n x n row-major matrices: element (i,j) is at index i*n + j.
# tmp, x, y are vectors of length n; tmp is scratch, y is the output.
#
# x86-64, System V AMD64 ABI, AT&T syntax (GNU as), SSE2/AVX/AVX2 only.
#
# NOTE (bug fix): the previous version used %rdi both as the value n and as
# the row-loop counter, so row i only accumulated n-i elements.  n now stays
# fixed in %rdi (so each row sums over all n columns) and a separate register
# (%r8) counts the rows.
# ---------------------------------------------------------------------------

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

        # Incoming arguments:
        #   rdi : n          xmm0 : alpha        xmm1 : beta
        #   rsi : A          rdx  : B            rcx  : tmp
        #   r8  : x          r9   : y

        vmovapd %xmm0, %xmm14          # alpha kept alive for all rows
        vmovapd %xmm1, %xmm15          # beta  kept alive for all rows

        movq    %rsi, %rbx             # rbx = &A[i][0]   (advances per row)
        movq    %rdx, %rbp             # rbp = &B[i][0]   (advances per row)
        movq    %rcx, %r12             # r12 = &tmp[i]    (advances per row)
        movq    %r8,  %r13             # r13 = x          (fixed)
        movq    %r9,  %r14             # r14 = &y[i]      (advances per row)

        movq    %rdi, %r15
        shlq    $3,   %r15             # r15 = 8*n : row stride in bytes

        movq    %rdi, %r8              # r8 = row counter; rdi keeps n forever

        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lrow:
        # Split the row length n into: 8*(n/8) + 4*((n>>2)&1) + (n&3).
        movq    %rdi, %rsi
        shrq    $3,   %rsi             # number of 8-element (64-byte) blocks
        movq    %rdi, %rdx
        shrq    $2,   %rdx
        andq    $1,   %rdx             # 1 if a leftover 4-element block exists
        movq    %rdi, %rcx
        andq    $3,   %rcx             # 0..3 scalar leftovers
        xorl    %eax, %eax             # byte offset j*8 inside the row

        vxorpd  %ymm2, %ymm2, %ymm2    # accA0
        vxorpd  %ymm3, %ymm3, %ymm3    # accA1
        vxorpd  %ymm4, %ymm4, %ymm4    # accB0
        vxorpd  %ymm5, %ymm5, %ymm5    # accB1
        vxorpd  %xmm6, %xmm6, %xmm6    # scalar tail sum for A
        vxorpd  %xmm7, %xmm7, %xmm7    # scalar tail sum for B

        testq   %rsi, %rsi
        je      .Lvec4

        .p2align 4
.Lvec8:                                 # 8 elements per iteration
        vmovupd (%r13,%rax), %ymm0      # x[j..j+3]
        vmovupd 32(%r13,%rax), %ymm1    # x[j+4..j+7]

        vmovupd (%rbx,%rax), %ymm8
        vmulpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm2, %ymm8, %ymm2     # accA0
        vmovupd 32(%rbx,%rax), %ymm9
        vmulpd  %ymm1, %ymm9, %ymm9
        vaddpd  %ymm3, %ymm9, %ymm3     # accA1

        vmovupd (%rbp,%rax), %ymm8
        vmulpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm4     # accB0
        vmovupd 32(%rbp,%rax), %ymm9
        vmulpd  %ymm1, %ymm9, %ymm9
        vaddpd  %ymm5, %ymm9, %ymm5     # accB1

        addq    $64, %rax
        decq    %rsi
        jne     .Lvec8

.Lvec4:                                 # at most one leftover 4-vector
        testq   %rdx, %rdx
        je      .Ltail
        vmovupd (%r13,%rax), %ymm0
        vmovupd (%rbx,%rax), %ymm8
        vmulpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm2, %ymm8, %ymm2
        vmovupd (%rbp,%rax), %ymm8
        vmulpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm4
        addq    $32, %rax

.Ltail:                                 # 0..3 scalar elements
        testq   %rcx, %rcx
        je      .Lreduce
        .p2align 4
.Lsc:
        vmovsd  (%r13,%rax), %xmm0      # x[j]
        vmovsd  (%rbx,%rax), %xmm8      # A[i][j]
        vmulsd  %xmm0, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm6, %xmm6
        vmovsd  (%rbp,%rax), %xmm8      # B[i][j]
        vmulsd  %xmm0, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        addq    $8, %rax
        decq    %rcx
        jne     .Lsc

.Lreduce:
        # Horizontal sum of the A accumulators -> xmm12
        vextractf128 $1, %ymm2, %xmm8   # high half of accA0
        vaddpd  %xmm2, %xmm8, %xmm8     # 2 partial sums
        vextractf128 $1, %ymm3, %xmm9   # high half of accA1
        vaddpd  %xmm3, %xmm9, %xmm9     # 2 partial sums
        vaddpd  %xmm8, %xmm9, %xmm10
        vshufpd $1, %xmm10, %xmm10, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm12
        vaddsd  %xmm6, %xmm12, %xmm12   # sumA

        # Horizontal sum of the B accumulators -> xmm13
        vextractf128 $1, %ymm4, %xmm8
        vaddpd  %xmm4, %xmm8, %xmm8
        vextractf128 $1, %ymm5, %xmm9
        vaddpd  %xmm5, %xmm9, %xmm9
        vaddpd  %xmm8, %xmm9, %xmm10
        vshufpd $1, %xmm10, %xmm10, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm13
        vaddsd  %xmm7, %xmm13, %xmm13   # sumB

        vmovsd  %xmm12, (%r12)          # tmp[i] = sumA
        vmulsd  %xmm14, %xmm12, %xmm12  # alpha * sumA
        vmulsd  %xmm15, %xmm13, %xmm13  # beta  * sumB
        vaddsd  %xmm13, %xmm12, %xmm12
        vmovsd  %xmm12, (%r14)          # y[i]

        addq    $8, %r12
        addq    $8, %r14
        addq    %r15, %rbx              # next row of A
        addq    %r15, %rbp              # next row of B
        decq    %r8                     # n itself stays untouched in %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
