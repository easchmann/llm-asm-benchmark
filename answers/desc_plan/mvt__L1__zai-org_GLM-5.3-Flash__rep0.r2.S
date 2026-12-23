# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j]   * y_1[j]   (row dot products)
# x2[i] += sum_j A[j][i]   * y_2[j]   (column update, done as scaled row sweeps)
#
# GNU assembler, AT&T syntax, System V x86-64 Linux. AVX/AVX2 (no AVX-512).

    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Incoming:
    #   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq %rdi, %rbx
    shlq $3, %rbx                 # rbx = row stride of A in bytes (8*n)

# ------------------------------------------------------------------
# Part 1: for each row i, x1[i] += (A row i) . y_1
# ------------------------------------------------------------------
    movq %rdi, %r12               # row counter
    movq %r9,  %r10               # r10 = current A row base
.Lp1_row:
    vpxor  %ymm0, %ymm0, %ymm0    # vector accumulator (all 4 lanes zeroed)
    vpxor  %xmm5, %xmm5, %xmm5    # scalar tail accumulator

    movq  %rcx, %r11              # r11 = &y_1[0] (reset for every row)

    # vector body: 4 doubles per iteration
    movq  %rdi, %rax
    shrq  $2, %rax
    jmp   .Lp1_vtest
.Lp1_vec:
    vmovupd (%r10), %ymm1         # A[i][j .. j+3]
    vmovupd (%r11), %ymm2         # y_1[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r10
    addq    $32, %r11
.Lp1_vtest:
    subq  $1, %rax
    jnc   .Lp1_vec

    # scalar tail: n & 3 remaining elements
    # (vector + tail together advance r10 by exactly 8*n = rbx bytes,
    #  so at this point r10 already points at the next row base)
    movq  %rdi, %rax
    andq  $3, %rax
    jmp   .Lp1_ttest
.Lp1_tail:
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm5, %xmm5
    addq   $8, %r10
    addq   $8, %r11
.Lp1_ttest:
    subq  $1, %rax
    jnc   .Lp1_tail

    # reduce 4-lane accumulator and add in tail sum and original x1[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm1   # low half + high half
    vhaddpd %xmm1, %xmm1, %xmm1   # collapse to lane 0
    vaddsd  %xmm5, %xmm1, %xmm1   # fold scalar tail
    vmovsd  (%rsi), %xmm2         # original x1[i]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)         # x1[i] = x1[i] + dot(...)

    addq $8, %rsi                 # advance &x1[i]
    subq $1, %r12
    jne  .Lp1_row

# ------------------------------------------------------------------
# Part 2 (loop-interchanged): for each j, x2[0..n-1] += A[j][0..n-1] * y_2[j]
# For each column i the contributions still arrive in increasing j order,
# one multiply-add each, so per-element accumulation order is unchanged.
# ------------------------------------------------------------------
    movq %rdi, %r12               # outer counter
    movq %r8,  %r13               # r13 = &y_2[j]
    movq %r9,  %r14               # r14 = A row j base
.Lp2_j:
    vbroadcastsd (%r13), %ymm3    # broadcast y_2[j] to 4 lanes

    # vector body: 4 doubles per iteration
    movq  %rdi, %rax
    shrq  $2, %rax
    movq  %rdx, %r15              # r15 = &x2[0] (reset every outer iteration)
    jmp   .Lp2_vtest
.Lp2_vec:
    vmovupd (%r15), %ymm0         # x2[4i .. 4i+3]
    vmovupd (%r14), %ymm1         # A[j][4i .. 4i+3]
    vmulpd  %ymm3, %ymm1, %ymm1   # * y_2[j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15)
    addq    $32, %r14
    addq    $32, %r15
.Lp2_vtest:
    subq  $1, %rax
    jnc   .Lp2_vec

    # scalar tail: n & 3 remaining elements
    # (vector + tail together advance r14 by exactly 8*n = rbx bytes,
    #  so at this point r14 already points at the next row base)
    movq  %rdi, %rax
    andq  $3, %rax
    jmp   .Lp2_ttest
.Lp2_tail:
    vmovsd (%r14), %xmm1          # A[j][i]
    vmulsd %xmm3, %xmm1, %xmm1    # * y_2[j]  (lane 0 of ymm3)
    vaddsd (%r15), %xmm1, %xmm1   # + x2[i]
    vmovsd %xmm1, (%r15)
    addq   $8, %r14
    addq   $8, %r15
.Lp2_ttest:
    subq  $1, %rax
    jnc   .Lp2_tail

    addq $8, %r13                 # next y_2 element
    subq $1, %r12
    jne  .Lp2_j

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size mvt, .-mvt
