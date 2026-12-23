# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# computes:
#   for i in 0..n-1: x1[i] += sum_j A[i*n + j] * y_1[j]     (row dot product)
#   for i in 0..n-1: x2[i] += sum_j A[j*n + i] * y_2[j]     (column dot product)
#
# System V AMD64 args: n=%rdi  x1=%rsi  x2=%rdx  y_1=%rcx  y_2=%r8  A=%r9

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r11 = 8*n : byte stride of one matrix row (also column stride in loop 2)
    mov     %rdi, %r11
    shl     $3, %r11

    # save x2 base in r12 (needed in second loop to recompute column offsets)
    mov     %rdx, %r12

/* ------------------------------------------------------------------ */
/* First loop:  x1[i] += sum_j A[i*n + j] * y_1[j]                     */
/*   Row i of A is contiguous, so the inner j loop is vectorized       */
/*   4 lanes (ymm) at a time with a scalar remainder.                  */
/*   NOTE: the scalar remainder is accumulated in a SEPARATE xmm       */
/*   register (xmm3), because scalar AVX ops on xmm0 would zero the    */
/*   upper lanes of ymm0 and destroy the vector accumulator.           */
/* Register use:                                                       */
/*   rbx = &x1[i]        rsi = end of x1                               */
/*   r13 = &A[i*n]       r14 = &A[i*n + j]   rax = &y_1[j]             */
/*   r15 = end of y_1    r10 = scratch                                 */
/* ------------------------------------------------------------------ */
    mov     %rsi, %rbx                  # rbx = x1 current
    lea     (%rbx,%rdi,8), %rsi         # rsi = x1 end
    mov     %r9, %r13                   # r13 = A row start (i = 0)
    lea     (%rcx,%rdi,8), %r15         # r15 = y_1 end

    .p2align 4
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0         # ymm0 = vector accumulator (4 lanes)
    vxorpd  %xmm3, %xmm3, %xmm3         # xmm3 = scalar tail accumulator
    mov     %rcx, %rax                  # rax = &y_1[0]
    mov     %r13, %r14                  # r14 = &A[i*n + 0]

    .p2align 4
.Lvec:                                  # while (&y_1[j] + 32) <= y_1_end
    lea     32(%rax), %r10
    cmp     %r15, %r10
    ja      .Ltail
    vmovupd (%rax), %ymm1               # y_1[j .. j+3]
    vmovupd (%r14), %ymm2               # A[i][j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    add     $32, %r14
    jmp     .Lvec

.Ltail:                                 # scalar remainder (0..3 elements)
    cmp     %r15, %rax
    jae     .Lhstore
    vmovsd  (%rax), %xmm1               # y_1[j]
    vmulsd  (%r14), %xmm1, %xmm1        # A[i][j] * y_1[j]
    vaddsd  %xmm1, %xmm3, %xmm3
    add     $8, %rax
    add     $8, %r14
    jmp     .Ltail

.Lhstore:                               # horizontal sum of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = [s2, s3]
    vaddpd  %xmm0, %xmm1, %xmm1         # xmm1 = [s0+s2, s1+s3]
    movhlps %xmm1, %xmm2                # xmm2 = s1+s3
    addsd   %xmm2, %xmm1                # s0+s1+s2+s3
    addsd   %xmm3, %xmm1                # + scalar tail part
    addsd   (%rbx), %xmm1               # += x1[i] (original value)
    vmovsd  %xmm1, (%rbx)               # x1[i] = result

    add     $8, %rbx                    # next row
    add     %r11, %r13                  # A row start += 8*n
    cmp     %rsi, %rbx
    jb      .Lrow

/* ------------------------------------------------------------------ */
/* Second loop:  x2[i] += sum_j A[j*n + i] * y_2[j]                    */
/*   Column access is strided, so we instead process 4 consecutive     */
/*   columns at a time: for each row j the 4 values A[j*n+i..i+3]      */
/*   are contiguous. Each accumulator lane follows the reference       */
/*   per-column accumulation order. Remainder columns use scalar code. */
/*   The vector accumulator ymm0 is only touched by full-width AVX     */
/*   ops, so no lane-zeroing issue arises here.                        */
/* Register use:                                                       */
/*   r12 = &x2[i0]       rsi = end of x2                               */
/*   r13 = &A[j*n + i0]  rax = &y_2[j]   r15 = end of y_2               */
/* ------------------------------------------------------------------ */
    lea     (%r12,%rdi,8), %rsi         # rsi = x2 end
    lea     (%r8,%rdi,8), %r15          # r15 = y_2 end

    .p2align 4
.Lblk:                                  # while (&x2[i0] + 32) <= x2_end
    lea     32(%r12), %r10
    cmp     %rsi, %r10
    ja      .Lcolstail
    vmovupd (%r12), %ymm0               # ymm0 = x2[i0 .. i0+3] (initials)
    mov     %r12, %r13
    sub     %rdx, %r13                  # i0 * 8
    add     %r9, %r13                   # r13 = &A[0*n + i0]
    mov     %r8, %rax                   # rax = &y_2[0]

    .p2align 4
.Lrows:                                 # for j = 0 .. n-1
    vbroadcastsd (%rax), %ymm1          # y_2[j] in all lanes
    vmovupd (%r13), %ymm2               # A[j][i0 .. i0+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     %r11, %r13                  # next row of A
    add     $8, %rax                    # next y_2 element
    cmp     %r15, %rax
    jb      .Lrows
    vmovupd %ymm0, (%r12)               # store x2[i0 .. i0+3]
    add     $32, %r12
    jmp     .Lblk

.Lcolstail:                             # remaining 0..3 columns, scalar
    cmp     %rsi, %r12
    jae     .Ldone
    vmovsd  (%r12), %xmm0               # acc = x2[i]
    mov     %r12, %r13
    sub     %rdx, %r13
    add     %r9, %r13                   # r13 = &A[0*n + i]
    mov     %r8, %rax                   # rax = &y_2[0]

    .p2align 4
.Ltrows:                                # for j = 0 .. n-1
    vmovsd  (%r13), %xmm1               # A[j*n + i]
    vmulsd  (%rax), %xmm1, %xmm1        # * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %r11, %r13
    add     $8, %rax
    cmp     %r15, %rax
    jb      .Ltrows
    vmovsd  %xmm0, (%r12)               # x2[i] = result
    add     $8, %r12
    jmp     .Lcolstail

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
