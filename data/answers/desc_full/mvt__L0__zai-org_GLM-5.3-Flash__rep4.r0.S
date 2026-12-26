# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n + j] * y_1[j]
# x2[i] += sum_j A[j*n + i] * y_2[j]
#
# System V ABI: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    # ------------------------------------------------------------------
    # First loop:  x1[i] += sum_j A[i*n + j] * y_1[j]
    # Vectorized over j (contiguous in A row i and y_1).
    # ------------------------------------------------------------------
    movq    %rdi, %r11
    andq    $-4, %r11               # j4 = n & ~3 (vector part limit)
    xorq    %r10, %r10              # i = 0
.Lk1_row:
    # rbx = A + i*n*8  (byte base of row i)
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %rbx

    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator = 0
    xorq    %rax, %rax              # j = 0
.Lk1_vec:
    vmovupd (%rbx,%rax,8), %ymm0    # A[i*n + j .. j+3]
    vmovupd (%rcx,%rax,8), %ymm1    # y_1[j .. j+3]
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lk1_vec

    # horizontal sum of the 4 accumulator lanes into xmm0[63:0]
    vextractf128 $1, %ymm3, %xmm0   # xmm0 = [d2, d3]
    vaddpd  %xmm3, %xmm0, %xmm0     # xmm0 = [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[63:0] = total

    # scalar remainder: j = j4 .. n-1
.Lk1_rem:
    vmovsd  (%rbx,%rax,8), %xmm1    # A[i*n + j]
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lk1_rem

    # x1[i] += sum
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lk1_row

    # ------------------------------------------------------------------
    # Second loop:  x2[i] += sum_j A[j*n + i] * y_2[j]
    # Vectorized over i in blocks of 4 (consecutive i are contiguous in
    # column access A[j*n + i]); y_2[j] is broadcast. Each lane is
    # accumulated in exactly the sequential j order of the reference.
    # ------------------------------------------------------------------
    movq    %rdi, %r11
    andq    $-4, %r11               # block limit over i
    movq    %rdi, %r12
    shlq    $3, %r12                # r12 = n*8 (row stride in bytes)
    xorq    %r10, %r10              # i = 0
.Lk2_blk:
    vmovupd (%rdx,%r10,8), %ymm0    # acc = x2[i .. i+3]
    movq    %r9, %rbp               # rbp = A + j*n
    xorq    %rax, %rax              # j = 0
.Lk2_vec:
    vmovupd     (%rbp,%r10,8), %ymm1        # A[j*n + i .. i+3]
    vbroadcastsd (%r8,%rax,8), %ymm2         # y_2[j]
    vmulpd      %ymm2, %ymm1, %ymm3
    vaddpd      %ymm3, %ymm0, %ymm0
    addq    %r12, %rbp                    # next row
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lk2_vec

    vmovupd %ymm0, (%rdx,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lk2_blk

    # no remainder columns?
    cmpq    %rdi, %r10
    jae     .Lk2_done

    # scalar remainder: i = (n & ~3) .. n-1
.Lk2_rem_i:
    vmovsd  (%rdx,%r10,8), %xmm0    # x2[i]
    leaq    (%r9,%r10,8), %rbx      # rbx = A + i*8 (A[j*n + i] base)
    xorq    %rax, %rax              # j = 0
    xorq    %rbp, %rbp              # rbp = j*n*8 (byte row offset)
.Lk2_rem_j:
    vmovsd  (%rbx,%rbp), %xmm1      # A[j*n + i]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1   # * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r12, %rbp
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lk2_rem_j
    vmovsd  %xmm0, (%rdx,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lk2_rem_i

.Lk2_done:
    vzeroupper
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mvt, .-mvt
