/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Pass 1: x1[i] += sum_j A[i*n+j] * y_1[j]        (row dot products)
 * Pass 2: for each row r: x2[0..n-1] += A[r*n+c] * y_2[r]
 *         (interchanged column form, contiguous access)
 */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    movq    %rdi, %rbx
    shlq    $3, %rbx                    /* rbx = 8*n = row stride in bytes */
    movq    %rdi, %r12
    andq    $-4, %r12                   /* r12 = n & ~3 (vector element bound) */

    /* ---------------- pass 1 ---------------- */
    xorl    %r10d, %r10d                /* r10 = i = 0 */
    movq    %r9, %rax                   /* rax = current row pointer */
.Lp1_outer:
    cmpq    %rdi, %r10
    jge     .Lp1_done
    vxorpd  %ymm0, %ymm0, %ymm0         /* accumulator = 0 */
    xorl    %r11d, %r11d                /* r11 = j = 0 */
.Lp1_vec:
    cmpq    %r12, %r11
    jge     .Lp1_reduce
    vmovupd (%rax,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lp1_vec
.Lp1_reduce:                            /* horizontal sum ymm0 -> xmm0 scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lp1_tail:                              /* remaining n mod 4 elements */
    cmpq    %rdi, %r11
    jge     .Lp1_store
    vmovsd  (%rax,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Lp1_tail
.Lp1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0 /* x1[i] += dot */
    vmovsd  %xmm0, (%rsi,%r10,8)
    addq    %rbx, %rax                  /* next row of A */
    incq    %r10
    jmp     .Lp1_outer
.Lp1_done:

    /* ---------------- pass 2 ---------------- */
    xorl    %r10d, %r10d                /* r10 = row r = 0 */
    movq    %r9, %rax                   /* rewind to first row of A */
.Lp2_outer:
    cmpq    %rdi, %r10
    jge     .Lp2_done
    vbroadcastsd (%r8,%r10,8), %ymm1    /* ymm1 = y_2[r] in all lanes */
    xorl    %r11d, %r11d                /* r11 = column c = 0 */
.Lp2_vec:
    cmpq    %r12, %r11
    jge     .Lp2_tail
    vmovupd (%rax,%r11,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)        /* x2[c..c+3] += A[r][c..c+3]*y_2[r] */
    addq    $4, %r11
    jmp     .Lp2_vec
.Lp2_tail:                              /* remaining n mod 4 columns */
    cmpq    %rdi, %r11
    jge     .Lp2_next
    vmovsd  (%rax,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         /* low lane of xmm1 holds y_2[r] */
    vaddsd  (%rdx,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)
    incq    %r11
    jmp     .Lp2_tail
.Lp2_next:
    addq    %rbx, %rax                  /* next row of A */
    incq    %r10
    jmp     .Lp2_outer
.Lp2_done:

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
