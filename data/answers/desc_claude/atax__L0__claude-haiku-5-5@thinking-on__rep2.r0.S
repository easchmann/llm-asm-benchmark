# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
#
# The dot products tmp[i] = sum_j A[i][j]*x[j] are accumulated in the same
# left-to-right scalar order as the reference C code (SSE2 scalar mulsd/addsd).
# The update y[j] += A[i][j]*tmp[i] is vectorized with SSE2 packed ops.
# Each y[j] still receives its contributions in the same order, so the
# results are bit-identical to the reference loop (no FMA is used).

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbx

    # ---- y[j] = 0.0 for j in [0, n) ----
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero_y:
    cmpq    %rsi, %rax
    jge     .Lzero_y_done
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_y
.Lzero_y_done:

    # rbx = n rounded down to an even count, for the packed loop
    movq    %rsi, %rbx
    andq    $-2, %rbx

    xorq    %r10, %r10              # i = 0

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # r11 = &A[i*n]
    movq    %r10, %r11
    imulq   %rsi, %r11
    leaq    (%rdx,%r11,8), %r11

    # ---- tmp[i] = sum_j A[i*n+j] * x[j] (sequential, scalar) ----
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Ldot:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    movsd   (%r11,%rax,8), %xmm1
    mulsd   (%rcx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ldot
.Ldot_done:
    movsd   %xmm0, (%r9,%r10,8)     # tmp[i] = xmm0 (low lane)

    # xmm2 = {tmp[i], tmp[i]}
    movapd  %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    # ---- y[j] += A[i*n+j] * tmp[i], packed by 2 ----
    xorl    %eax, %eax
.Laxpy_pair:
    cmpq    %rbx, %rax
    jge     .Laxpy_tail
    movupd  (%r11,%rax,8), %xmm1
    mulpd   %xmm2, %xmm1
    movupd  (%r8,%rax,8), %xmm3
    addpd   %xmm1, %xmm3
    movupd  %xmm3, (%r8,%rax,8)
    addq    $2, %rax
    jmp     .Laxpy_pair

.Laxpy_tail:
    cmpq    %rsi, %rax
    jge     .Lnext_i
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1            # xmm0 low lane still holds tmp[i]
    addsd   (%r8,%rax,8), %xmm1
    movsd   %xmm1, (%r8,%rax,8)

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Ldone:
    popq    %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
