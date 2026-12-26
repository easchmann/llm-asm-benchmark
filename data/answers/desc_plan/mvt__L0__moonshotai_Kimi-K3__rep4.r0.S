    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %rbx
    leaq    (,%rdi,8), %rbx       # rbx = 8*n (row stride / full vector byte length)
    movq    %rbx, %rax
    andq    $-32, %rax            # rax = 32*floor(n/4) (end of 4-wide part)

    # ---------------- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] -----------
    movq    %r9, %r11             # r11 = &A[i*n]
.Lp1_row:
    vxorpd  %xmm0, %xmm0, %xmm0   # 4-lane accumulator = 0 (zeroes all of ymm0)
    xorl    %r10d, %r10d          # r10 = byte offset within row
    cmpq    %rax, %r10
    jae     .Lp1_reduce           # n < 4: skip vector loop
.Lp1_vec:
    vmovupd (%r11,%r10), %ymm1
    vmulpd  (%rcx,%r10), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r10
    cmpq    %rax, %r10
    jb      .Lp1_vec
.Lp1_reduce:                      # horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rbx, %r10
    jae     .Lp1_store            # n % 4 == 0: no tail
.Lp1_tail:
    vmovsd  (%r11,%r10), %xmm1
    vmulsd  (%rcx,%r10), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r10
    cmpq    %rbx, %r10
    jb      .Lp1_tail
.Lp1_store:
    vaddsd  (%rsi), %xmm0, %xmm0  # fold in initial x1[i]
    vmovsd  %xmm0, (%rsi)
    addq    %rbx, %r11            # advance to next row of A
    addq    $8, %rsi              # advance to x1[i+1]
    decq    %rdi
    jnz     .Lp1_row

    # ---------------- Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] -----------
    # Interchanged: for each row j, x2[0..n-1] += y_2[j] * A[j*n .. j*n+n-1]
    movq    %rbx, %rdi
    shrq    $3, %rdi              # rdi = n (row counter again)
    movq    %r9, %r11             # r11 = &A[j*n]
.Lp2_row:
    vbroadcastsd (%r8), %ymm3     # s = y_2[j] in all four lanes
    xorl    %r10d, %r10d
    cmpq    %rax, %r10
    jae     .Lp2_tail_test        # n < 4: skip vector loop
.Lp2_vec:
    vmovupd (%rdx,%r10), %ymm0
    vmovupd (%r11,%r10), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r10)
    addq    $32, %r10
    cmpq    %rax, %r10
    jb      .Lp2_vec
.Lp2_tail_test:
    cmpq    %rbx, %r10
    jae     .Lp2_next             # n % 4 == 0: no tail
.Lp2_tail:
    vmovsd  (%rdx,%r10), %xmm0
    vmulsd  (%r11,%r10), %xmm3, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r10)
    addq    $8, %r10
    cmpq    %rbx, %r10
    jb      .Lp2_tail
.Lp2_next:
    addq    %rbx, %r11            # advance to next row of A
    addq    $8, %r8               # advance to y_2[j+1]
    decq    %rdi
    jnz     .Lp2_row

    vzeroupper
    popq    %rbx
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
