# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r13              # r13 = n
    mov     %rdi, %rax
    shl     $3, %rax                # rax = 8*n
    mov     %rax, %rbx              # rbx = 8*n (row stride in bytes)
    andq    $-64, %rax              # 8*(n & ~7): vector portion end (mult. of 64)
    mov     %rax, %r11              # r11 = vector byte end

# ---------------- Phase 1: x1[i] += sum_j A[i][j] * y_1[j] ----------------
    mov     %r9, %r12               # r12 = current row of A
    xor     %r10d, %r10d            # i = 0
.Lp1_outer:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 1
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 2
    xor     %eax, %eax              # inner byte offset j

.Lp1_vec:
    cmp     %r11, %rax
    jae     .Lp1_tail
    vmovupd (%r12,%rax), %ymm2      # A[i][j .. j+3]
    vmovupd (%rcx,%rax), %ymm3      # y_1[j .. j+3]   (rcx stays fixed!)
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # acc 1
    vmovupd 32(%r12,%rax), %ymm4    # A[i][j+4 .. j+7]
    vmovupd 32(%rcx,%rax), %ymm5    # y_1[j+4 .. j+7]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1     # acc 2
    add     $64, %rax
    jmp     .Lp1_vec

.Lp1_tail:
    vxorpd  %xmm6, %xmm6, %xmm6
.Lp1_tail_loop:
    cmp     %rbx, %rax
    jae     .Lp1_reduce
    vmovsd  (%r12,%rax), %xmm2      # A[i][j]
    vmulsd  (%rcx,%rax), %xmm2, %xmm2   # * y_1[j]
    vaddsd  %xmm2, %xmm6, %xmm6
    add     $8, %rax
    jmp     .Lp1_tail_loop

.Lp1_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0     # combine the two accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = high half sum
    vaddsd  %xmm1, %xmm0, %xmm0     # full 4-lane sum in xmm0 lane 0
    vaddsd  %xmm6, %xmm0, %xmm0     # add scalar tail sum
    vmovsd  (%rsi), %xmm1           # original x1[i] (read before store)
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)           # x1[i] += row sum
    add     $8, %rsi                # next x1 element
    add     %rbx, %r12              # next row of A
    # NOTE: rcx (y_1 base) is NOT advanced — y_1 indexing is [j] only
    inc     %r10
    cmp     %r10, %r13
    ja      .Lp1_outer

# ---------------- Phase 2: x2[i] += sum_j A[j][i] * y_2[j] ----------------
    mov     %r9, %r12               # restart at row 0 of A
    xor     %r10d, %r10d            # row j = 0
.Lp2_outer:
    vbroadcastsd (%r8), %ymm0       # all lanes = y_2[j] (low lane = scalar)
    xor     %eax, %eax              # inner byte offset (columns)

.Lp2_vec:
    cmp     %r11, %rax
    jae     .Lp2_tail
    vmovupd (%rdx,%rax), %ymm3      # x2[i .. i+3]
    vmovupd (%r12,%rax), %ymm1      # A[j][i .. i+3]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rax)
    vmovupd 32(%rdx,%rax), %ymm3    # x2[i+4 .. i+7]
    vmovupd 32(%r12,%rax), %ymm1    # A[j][i+4 .. i+7]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdx,%rax)
    add     $64, %rax
    jmp     .Lp2_vec

.Lp2_tail:
.Lp2_tail_loop:
    cmp     %rbx, %rax
    jae     .Lp2_next
    vmovsd  (%rdx,%rax), %xmm3      # x2[i]
    vmovsd  (%r12,%rax), %xmm1      # A[j][i]
    vmulsd  %xmm0, %xmm1, %xmm1     # * y_2[j] (low lane of ymm0)
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rax)
    add     $8, %rax
    jmp     .Lp2_tail_loop

.Lp2_next:
    add     %rbx, %r12              # next row of A
    add     $8, %r8                 # next y_2 element
    inc     %r10
    cmp     %r10, %r13
    ja      .Lp2_outer

    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   mvt, . - mvt
