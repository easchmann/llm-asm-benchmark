        .text
        .globl  gemm
        .type   gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 entry state:
#   %rdi = ni, %rsi = nj, %rdx = nk
#   %rcx = C,  %r8  = A,  %r9  = B
#   %xmm0 = alpha, %xmm1 = beta
#
# All matrices are row-major:
#   A : ni x nk   (element (i,k) at A[i*nk + k])
#   B : nk x nj   (element (k,j) at B[k*nj + j])
#   C : ni x nj   (element (i,j) at C[i*nj + j])
#
# C := beta * C + alpha * (A * B)

gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        # alpha and beta kept in memory so that they can never be
        # clobbered by the vector loop accumulators.
        vmovsd  %xmm0, 8(%rsp)              # alpha
        vmovsd  %xmm1, (%rsp)               # beta

        # ymm10 = alpha x 4 ,  ymm14 = beta x 4  (read-only constants)
        vbroadcastsd    8(%rsp), %ymm10
        vbroadcastsd    (%rsp), %ymm14

        leaq    (,%rsi,8), %r11             # %r11 = 8*nj : stride of B rows and C rows
        movq    %rsi, %rax
        andq    $-4, %rax
        leaq    (,%rax,8), %r15             # %r15 = 8*(nj & ~3):
                                            #   [0, %r15) holds complete 4-wide groups

        movq    %rcx, %r14                  # %r14 = &C[i][0]
        movq    %r8, %r12                   # %r12 = &A[i][0]
        movq    %r9, %r13                   # %r13 = &B[0][0]

        testq   %rdi, %rdi
        jle     .Ldone

# ------------------------------------------------------------------
#   main loop over the rows of A (and C)
# ------------------------------------------------------------------
.Lrow:
        # -------- C(i,:) *= beta --------
        xorl    %eax, %eax
.Lsvec:
        cmpq    %r15, %rax
        jae     .Lsvec_done
        vmovupd (%r14,%rax), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%rax)
        addq    $32, %rax
        jmp     .Lsvec
.Lsvec_done:
        cmpq    %r11, %rax
        jae     .Lsscal_done
.Lsscal:
        vmovsd  (%r14,%rax), %xmm2
        vmulsd  (%rsp), %xmm2, %xmm2        # * beta (from memory)
        vmovsd  %xmm2, (%r14,%rax)
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Lsscal
.Lsscal_done:

        # -------- C(i,:) += alpha * (A(i,:) x B(:, :)) --------
        xorl    %eax, %eax                  # byte offset of the current column group

        # ---- 8-column groups (two ymm accumulators) ----
.Lb8loop:
        leaq    64(%rax), %r10
        cmpq    %r15, %r10
        ja      .Lb4loop                    # < 8 complete groups of 4 columns left

        movq    %rdx, %rcx                  # k counter = nk
        movq    %r12, %r8                   # &A[i][0]
        movq    %r13, %r9
        addq    %rax, %r9                   # &B[0][j]
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.Lb8k:
        vbroadcastsd    (%r8), %ymm8        # ymm8 = A[i][k]

        vmovupd         (%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm0, %ymm9, %ymm0

        vmovupd         32(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm1, %ymm9, %ymm1

        addq    $8, %r8                     # next k of A
        addq    %r11, %r9                   # next row of B
        decq    %rcx
        jnz     .Lb8k

        vmulpd          %ymm10, %ymm0, %ymm0
        vaddpd          (%r14,%rax), %ymm0, %ymm0
        vmovupd         %ymm0, (%r14,%rax)

        vmulpd          %ymm10, %ymm1, %ymm1
        vaddpd          32(%r14,%rax), %ymm1, %ymm1
        vmovupd         %ymm1, 32(%r14,%rax)

        addq    $64, %rax
        jmp     .Lb8loop

        # ---- one remaining 4-column group (if any) ----
.Lb4loop:
        cmpq    %r15, %rax
        jae     .Lb1check

        movq    %rdx, %rcx
        movq    %r12, %r8
        movq    %r13, %r9
        addq    %rax, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
.Lb4k:
        vbroadcastsd    (%r8), %ymm8
        vmovupd         (%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm0, %ymm9, %ymm0
        addq    $8, %r8
        addq    %r11, %r9
        decq    %rcx
        jnz     .Lb4k

        vmulpd          %ymm10, %ymm0, %ymm0
        vaddpd          (%r14,%rax), %ymm0, %ymm0
        vmovupd         %ymm0, (%r14,%rax)

        addq    $32, %rax
        jmp     .Lb4loop

        # ---- the last 0..3 columns, computed one by one ----
.Lb1check:
        cmpq    %r11, %rax
        jae     .Lrow_next
.Lb1loop:
        vxorpd  %xmm2, %xmm2, %xmm2         # accumulator = 0
        movq    %r12, %r8
        movq    %r13, %r9
        addq    %rax, %r9
        movq    %rdx, %rcx
.Lb1k:
        vmovsd  (%r8), %xmm3
        vmulsd  (%r9), %xmm3, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm2
        addq    $8, %r8
        addq    %r11, %r9
        decq    %rcx
        jnz     .Lb1k

        vmulsd  8(%rsp), %xmm2, %xmm2       # * alpha (from memory)
        vaddsd  (%r14,%rax), %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%rax)

        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Lb1loop

        # ---- next row ----
.Lrow_next:
        leaq    (%r12,%rdx,8), %r12         # A row pointer += nk
        addq    %r11, %r14                  # C row pointer += nj
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm
