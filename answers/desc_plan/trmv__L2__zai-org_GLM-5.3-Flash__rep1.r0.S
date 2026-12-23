# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L is n x n lower triangular, row-major; only j <= i entries are used.
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX + FMA3 (no AVX-512).

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments
    mov  %rdi, %rbx          # rbx = n
    mov  %rsi, %r12          # r12 = L base (start of current row)
    mov  %rdx, %r13          # r13 = x base
    mov  %rcx, %r14          # r14 = current y element pointer
    xor  %r15, %r15          # r15 = row index i

.Lrow_loop:
    # rowlen = i + 1 (number of valid elements in row i, including diagonal)
    mov  %r15, %rdx
    inc  %rdx                # rdx = rowlen

    mov  %rdx, %rcx
    shr  $2, %rcx            # rcx = v = rowlen >> 2  (number of full 4-vectors)
    mov  %rcx, %rdi
    and  $1, %rdi            # rdi = s = v & 1        (one leftover vector?)
    shr  $1, %rcx            # rcx = p = v >> 1       (number of vector pairs)

    mov  %r12, %rsi          # rsi = run pointer into current L row
    mov  %r13, %rax          # rax = run pointer into x

    # Zero accumulators (two independent FMA chains for latency hiding)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    # Main vector loop: two 4-double vectors per iteration (8 doubles),
    # requires rowlen >= 8 so that both vectors stay within j <= i.
.Lvec_pairs:
    test %rcx, %rcx
    jz   .Lvec_single
    vmovupd   (%rsi), %ymm2
    vfmadd231pd (%rax), %ymm2, %ymm0     # acc0 += L[j..j+3] * x[j..j+3]
    vmovupd   32(%rsi), %ymm3
    vfmadd231pd 32(%rax), %ymm3, %ymm1   # acc1 += L[j+4..j+7] * x[j+4..j+7]
    add  $64, %rsi
    add  $64, %rax
    dec  %rcx
    jnz  .Lvec_pairs

    # One leftover vector (4 doubles), if v is odd: still fully within j <= i.
.Lvec_single:
    test %rdi, %rdi
    jz   .Ltail
    vmovupd   (%rsi), %ymm2
    vfmadd231pd (%rax), %ymm2, %ymm0
    add  $32, %rsi
    add  $32, %rax

    # Scalar tail: the remaining rowlen & 3 elements (0..3 iterations).
    # Never reads past the diagonal: these are the last elements of row i.
.Ltail:
    vxorpd %xmm4, %xmm4, %xmm4           # scalar tail accumulator
    mov  %r15, %rcx
    inc  %rcx
    and  $3, %rcx            # tail element count
    jz   .Lreduce
.Ltail_loop:
    vmovsd   (%rsi), %xmm2               # load L[j]
    vfmadd231sd (%rax), %xmm2, %xmm4     # tail += L[j] * x[j]
    add  $8, %rsi
    add  $8, %rax
    dec  %rcx
    jnz  .Ltail_loop

    # Horizontal reduction of the two vector accumulators, add tail, store y[i].
.Lreduce:
    vaddpd    %ymm1, %ymm0, %ymm0        # merge pair accumulators
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [s2, s3]
    vaddpd    %xmm1, %xmm0, %xmm0        # xmm0 = [s0+s2, s1+s3]
    vhaddpd   %xmm0, %xmm0, %xmm0        # xmm0 low lane = s0+s1+s2+s3
    vaddsd    %xmm4, %xmm0, %xmm0        # add scalar tail sum
    vmovsd    %xmm0, (%r14)              # y[i] = result

    # Advance: y pointer by 1 element, L row start by n elements, i by 1.
    add  $8, %r14
    lea  (%r12,%rbx,8), %r12
    inc  %r15
    cmp  %rbx, %r15
    jne  .Lrow_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size trmv, .-trmv
