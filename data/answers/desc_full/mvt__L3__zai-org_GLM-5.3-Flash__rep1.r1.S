# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   for i in 0..n-1:
#     x1[i] += sum_j A[i*n + j] * y_1[j]     (row dot product)
#     x2[i] += sum_j A[j*n + i] * y_2[j]     (column dot product, A^T * y_2)
#
# A is n x n row-major. Uses AVX (256-bit) for the row dot product;
# the column access is strided by n elements, so it is done with
# scalar SIMD ops (unrolled by 2 with two accumulators).
#
# System V AMD64 args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    .text
    .globl  mvt
    .p2align 4
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbp          # rbp = n (loop-invariant)
    mov     %rsi, %rbx          # rbx = running pointer into x1
    mov     %rdx, %r12          # r12 = running pointer into x2
    mov     %r9,  %r10          # r10 = A base address
    mov     %rdi, %r13
    shl     $3, %r13            # r13 = n*8  (row stride in bytes)
    xor     %r14d, %r14d        # r14 = i*n*8 (byte offset of row i in A)
    xor     %edi, %edi          # rdi = i*8   (byte offset of column i in A)
    mov     %rdx, %rsi          # rsi = i (loop counter, counts down; rdx free now)
    # (rdx held x2 originally; we already copied it to r12, so rsi can alias it)
    mov     %rbp, %rdx          # rdx = i counter begins at n

.Lloop_i:
    # ---------------- row dot: accumulate into ymm0 ----------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r10, %rax
    add     %r14, %rax          # rax = &A[i][0]
    xor     %r15d, %r15d        # r15 = j
    mov     %rbp, %r9
    and     $-4, %r9            # r9 = n & ~3  (vector body count)

.Lrow_vec:
    cmp     %r9, %r15
    jae     .Lrow_tail
    vmovupd (%rax,%r15,8), %ymm1
    vmovupd (%rcx,%r15,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r15
    jmp     .Lrow_vec

.Lrow_tail:
    cmp     %rbp, %r15
    jae     .Lrow_done
    vmovsd  (%rax,%r15,8), %xmm1
    vmulsd  (%rcx,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r15
    jmp     .Lrow_tail

.Lrow_done:
    # horizontal sum of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = total sum
    vaddsd  (%rbx), %xmm0, %xmm0    # += initial x1[i]
    vmovsd  %xmm0, (%rbx)
    add     $8, %rbx

    # ---------------- column dot: A[j*n + i], strided by n*8 ----------------
    vxorpd  %xmm3, %xmm3, %xmm3     # accumulator 0 (even j)
    vxorpd  %xmm4, %xmm4, %xmm4     # accumulator 1 (odd  j)
    mov     %r10, %rax
    add     %rdi, %rax              # rax = &A[0][i]  (byte offset i*8)
    xor     %r15d, %r15d            # r15 = j
    mov     %rbp, %r9
    and     $-2, %r9                # r9 = n & ~1

.Lcol_vec:
    cmp     %r9, %r15
    jae     .Lcol_tail
    vmovsd  (%rax), %xmm1
    vmulsd  (%r8,%r15,8), %xmm1, %xmm1
    vmovsd  (%rax,%r13), %xmm2
    vmulsd  8(%r8,%r15,8), %xmm2, %xmm2
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm4, %xmm4
    add     %r13, %rax
    add     %r13, %rax
    add     $2, %r15
    jmp     .Lcol_vec

.Lcol_tail:
    cmp     %rbp, %r15
    jae     .Lcol_done
    vmovsd  (%rax), %xmm1
    vmulsd  (%r8,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     %r13, %rax
    inc     %r15
    jmp     .Lcol_tail

.Lcol_done:
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  (%r12), %xmm3, %xmm3    # += initial x2[i]
    vmovsd  %xmm3, (%r12)
    add     $8, %r12

    # advance to next row / iteration
    add     %r13, %r14              # row offset   += n*8
    add     $8, %rdi                # column offset += 8
    dec     %rdx
    jnz     .Lloop_i

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
