#
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A);
#
# System V AMD64 ABI:  rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A
#
# Loop 1 (x1) is vectorised over j (the contiguous dimension of the row of A)
# with 4-wide AVX; the four lanes hold independent partial sums that are
# reduced at the end of the row.  Leftover elements (n & 3) are done scalar.
#
# Loop 2 (x2) accesses A column-wise, so we vectorise over i and loop over j
# as the outer loop (each row of A is then contiguous).  For every i the
# terms are added in exactly the C order j = 0,1,2,... one multiply and one
# add at a time, so the result is bit-identical to the reference.  Leftovers
# are again handled scalar.
#
# Callee-saved registers used:
#   rbx = n, r12 = 8*n (row stride in bytes), r14 = n & ~3, r15 = n & 3
#

        .text
        .p2align 4,,15
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # n
        testq   %rbx, %rbx
        jle     .Lret                   # n <= 0 -> nothing to do

        imulq   $8, %rbx, %r12          # row stride in bytes
        movq    %rbx, %r14
        andq    $-4, %r14               # n4 = n & ~3  (words)
        movq    %rbx, %r15
        andq    $3, %r15                # nt = n & 3   (leftover words)

        # ----------------------------------------------------------------
        # Loop 1:  x1[i] += sum_j A[i*n + j] * y_1[j]
        # ----------------------------------------------------------------
        movq    %r9, %r13               # current row of A
        movq    %rsi, %r10              # pointer to x1[i]
        movq    %rbx, %r11              # row counter

.L1_row:
        vmovsd  (%r10), %xmm0           # scalar accumulator = x1[i]
        vxorpd  %ymm1, %ymm1, %ymm1     # 4-lane partial sums
        movq    %r13, %rax              # walk through the row of A
        movq    %rcx, %rsi              # walk through y_1
        leaq    (%r13,%r14,8), %rdi     # end of the vectorised part
        cmpq    %rdi, %rax
        jae     .L1_tail

        .p2align 4
.L1_vec:
        vmovupd (%rax), %ymm2           # A[i*n + j ... j+3]
        vmovupd (%rsi), %ymm3           # y_1[j ... j+3]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $32, %rax
        addq    $32, %rsi
        cmpq    %rdi, %rax
        jb      .L1_vec

.L1_tail:
        movq    %r15, %rdi              # leftover count (0..3)
        testq   %rdi, %rdi
        je      .L1_reduce
.L1_tail_loop:
        vmovsd  (%rax), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rax
        addq    $8, %rsi
        decq    %rdi
        jne     .L1_tail_loop

.L1_reduce:
        vextractf128 $1, %ymm1, %xmm2   # high two lanes
        vaddpd  %xmm1, %xmm2, %xmm2     # two-lane partial sums
        vaddsd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)           # x1[i] = ...

        addq    $8, %r10
        addq    %r12, %r13
        decq    %r11
        jne     .L1_row

        # ----------------------------------------------------------------
        # Loop 2:  x2[i] += sum_j A[j*n + i] * y_2[j]
        #   outer loop over j, inner (vector) loop over i
        # ----------------------------------------------------------------
        movq    %r9, %r13               # reset to base of A  (FIX)
        movq    %rbx, %r11              # j counter = n

.L2_row:
        vbroadcastsd (%r8), %ymm4       # y_2[j] broadcast to all lanes
        movq    %r13, %rax              # walk through row A[j*n + ...]
        movq    %rdx, %rsi              # walk through x2
        leaq    (%rsi,%r14,8), %rdi     # end of the vectorised part
        cmpq    %rdi, %rsi
        jae     .L2_tail

        .p2align 4
.L2_vec:
        vmovupd (%rax), %ymm2           # A[j*n + i ... i+3]
        vmulpd  %ymm4, %ymm2, %ymm2
        vmovupd (%rsi), %ymm3           # x2[i ... i+3]
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%rsi)
        addq    $32, %rax
        addq    $32, %rsi
        cmpq    %rdi, %rsi
        jb      .L2_vec

.L2_tail:
        movq    %r15, %rdi              # leftover count (0..3)
        testq   %rdi, %rdi
        je      .L2_next
        vmovsd  (%r8), %xmm5            # y_2[j]
.L2_tail_loop:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rsi), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi)
        addq    $8, %rax
        addq    $8, %rsi
        decq    %rdi
        jne     .L2_tail_loop

.L2_next:
        addq    %r12, %r13              # next row of A
        addq    $8, %r8                 # next element of y_2
        decq    %r11
        jne     .L2_row

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
