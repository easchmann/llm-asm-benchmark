# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   for i = 0 .. n-1:
#     x1[i] += sum_j A[i*n + j] * y_1[j]        (A * y_1, row-wise)
#     x2[i] += sum_j A[j*n + i] * y_2[j]        (A^T * y_2, strided column)
#
# A is n x n row-major. Row dot product uses AVX (256-bit, two
# accumulators, 8 doubles per iteration) plus a scalar tail; the column
# dot product has stride n and is done scalar, unrolled by 2.
#
# IMPORTANT: the horizontal reduction of the ymm accumulators is done
# BEFORE the scalar tail loop. VEX-128 instructions zero bits 255:128 of
# the destination ymm, so doing scalar vaddsd on xmm0 before extracting
# the upper partial sums would destroy them.
#
# System V AMD64 args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10          # r10 = n (constant)
    mov     %rsi, %rbx          # rbx = &x1[0]
    mov     %rdx, %r12          # r12 = &x2[0]
    mov     %rdi, %r13
    shl     $3, %r13            # r13 = 8n (row stride in bytes)
    mov     %r9,  %r14          # r14 = A base; also advances as column base
    mov     %r9,  %rbp          # rbp = current row base &A[i][0]
    mov     %rdi, %rdx          # rdx = outer loop counter (n down to 1)

.Lloop_i:
    # ---------------- x1[i] += dot(A row i, y_1) ----------------
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator for even 8-element chunks
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator for odd  8-element chunks
    mov     %r10, %r9
    and     $-8, %r9                # r9 = n & ~7 (vector body length)
    xor     %eax, %eax              # rax = j

.Lrow_vec:
    cmp     %r9, %rax
    jae     .Lrow_reduce
    vmovupd (%rbp,%rax,8), %ymm2    # A[i][j .. j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rbp,%rax,8), %ymm3  # A[i][j+4 .. j+7]
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rax
    jmp     .Lrow_vec

.Lrow_reduce:
    # reduce the 4-lane partials to a scalar BEFORE the scalar tail
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # (s0+s2, s1+s3)
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = vector-part total

.Lrow_tail:
    cmp     %r10, %rax
    jae     .Lrow_store
    vmovsd  (%rbp,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Lrow_tail

.Lrow_store:
    vaddsd  (%rbx), %xmm0, %xmm0    # += initial x1[i]
    vmovsd  %xmm0, (%rbx)
    add     $8, %rbx

    # ---------------- x2[i] += dot(A column i, y_2) ----------------
    vxorpd  %xmm3, %xmm3, %xmm3     # accumulator (even j)
    vxorpd  %xmm4, %xmm4, %xmm4     # accumulator (odd  j)
    mov     %r14, %r11              # r11 = &A[j][i], starts at &A[0][i]
    xor     %r15d, %r15d            # r15 = j
    mov     %r10, %r9
    and     $-2, %r9                # r9 = n & ~1

.Lcol_vec:
    cmp     %r9, %r15
    jae     .Lcol_tail
    vmovsd  (%r11), %xmm1           # A[j][i]
    vmulsd  (%r8,%r15,8), %xmm1, %xmm1
    vmovsd  (%r11,%r13), %xmm2      # A[j+1][i]
    vmulsd  8(%r8,%r15,8), %xmm2, %xmm2
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm4, %xmm4
    add     %r13, %r11
    add     %r13, %r11
    add     $2, %r15
    jmp     .Lcol_vec

.Lcol_tail:
    cmp     %r10, %r15
    jae     .Lcol_done
    vmovsd  (%r11), %xmm1
    vmulsd  (%r8,%r15,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     %r13, %r11
    inc     %r15
    jmp     .Lcol_tail

.Lcol_done:
    vaddsd  %xmm4, %xmm3, %xmm3     # combine accumulators
    vaddsd  (%r12), %xmm3, %xmm3    # += initial x2[i]
    vmovsd  %xmm3, (%r12)
    add     $8, %r12

    # advance to next row / next output element
    add     %r13, %rbp              # row base += n*8 bytes
    add     $8, %r14                # column base += 8 bytes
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
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
