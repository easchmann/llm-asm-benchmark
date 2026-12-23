# mvt: x1 += A * y_1 ; x2 += A^T * y_2
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Argument registers (SysV AMD64):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A
#
# These six registers are kept constant (never overwritten) throughout the
# function; all loop variables use rax, r10, r11 (caller-saved, no need to
# preserve) and r12 (callee-saved, saved/restored with push/pop).

    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %r12
    movq    %rdi, %r12          # r12 = n
    subq    $4, %r12            # r12 = n - 4  (vector loop bound, signed)

    # ---------------------------------------------------------------
    # Loop 1: for i in 0..n-1: x1[i] += dot(A[i,:], y_1)
    # ---------------------------------------------------------------
    movq    %r9, %r10           # row_ptr = A
    xorq    %r11, %r11          # i = 0
.L1_outer:
    cmpq    %rdi, %r11
    jge     .L1_outer_done

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0
    xorq    %rax, %rax          # j = 0

.L1_vec:
    cmpq    %r12, %rax
    jg      .L1_tail
    vmovupd (%r10,%rax,8), %ymm1   # A[i, j..j+3]
    vmovupd (%rcx,%rax,8), %ymm2   # y_1[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .L1_vec

.L1_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total of 4 partial sums

.L1_scalar:
    cmpq    %rdi, %rax
    jge     .L1_store
    vmovsd  (%r10,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .L1_scalar

.L1_store:
    vmovsd  (%rsi,%r11,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r11,8)

    leaq    (%r10,%rdi,8), %r10     # row_ptr += n * 8  (next row)
    incq    %r11
    jmp     .L1_outer
.L1_outer_done:

    # ---------------------------------------------------------------
    # Loop 2: for i in 0..n-1: x2[j] += A[i,j] * y_2[i]   (for all j)
    # ---------------------------------------------------------------
    movq    %r9, %r10           # row_ptr = A
    xorq    %r11, %r11          # i = 0
.L2_outer:
    cmpq    %rdi, %r11
    jge     .L2_outer_done

    vbroadcastsd (%r8,%r11,8), %ymm0   # yi broadcast to all lanes
    xorq    %rax, %rax          # j = 0

.L2_vec:
    cmpq    %r12, %rax
    jg      .L2_tail
    vmovupd (%r10,%rax,8), %ymm1   # A[i, j..j+3]
    vmovupd (%rdx,%rax,8), %ymm2   # x2[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .L2_vec

.L2_tail:
.L2_scalar:
    cmpq    %rdi, %rax
    jge     .L2_next
    vmovsd  (%r10,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rax,8)
    incq    %rax
    jmp     .L2_scalar

.L2_next:
    leaq    (%r10,%rdi,8), %r10     # row_ptr += n * 8  (next row)
    incq    %r11
    jmp     .L2_outer
.L2_outer_done:

    popq    %r12
    vzeroupper
    ret
    .size mvt, .-mvt
