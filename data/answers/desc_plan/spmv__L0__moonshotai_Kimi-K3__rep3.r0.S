# spmv.S -- CSR sparse matrix-vector multiply, x86-64, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#   rdi = nrows
#   rsi = ncols (unused: CSR row bounds come entirely from rowptr)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y   (7th argument, on the stack)
#
# Register use (all caller-saved, nothing pushed or restored):
#   rdi  row countdown (rows remaining)
#   rdx  running pointer: [rdx]=rowptr[i], [rdx+8]=rowptr[i+1]
#   rcx  base of col (unchanged)
#   r8   base of val (unchanged)
#   r9   base of x (unchanged)
#   r10  running store pointer into y
#   r11  k, global nonzero index
#   rax  b = rowptr[i+1], end index of current row
#   rsi  vector-loop bound (b-4), then scalar-loop temp col[k]
#   ymm0 4-lane accumulator / reduction
#   ymm1 val[k..k+3] then product
#   ymm2 col[k..k+3] (gather indices, 4 qwords)
#   ymm3 gathered x[col[k..k+3]]
#   ymm4 gather mask (rebuilt each iteration: gathers zero it)
#   xmm0/xmm1 horizontal reduction and scalar remainder

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           # r10 = y (7th argument)

.Lrow_loop:                         # do-while: nrows >= 1 is guaranteed
    movq    (%rdx), %r11            # k  = rowptr[i]
    movq    8(%rdx), %rax           # b  = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator = 0.0
    leaq    -4(%rax), %rsi          # vector bound = b - 4

    # ---- vector inner loop: while (k <= b-4), 4 nonzeros per step ----
.Lvec_test:
    cmpq    %rsi, %r11
    jg      .Lvec_done              # k > b-4: fewer than 4 left in row
    vmovupd (%r8,%r11,8), %ymm1     # val[k..k+3]
    vmovdqu (%rcx,%r11,8), %ymm2    # col[k..k+3] (qword indices)
    vpcmpeqd %ymm4, %ymm4, %ymm4    # all-ones gather mask
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3   # x[col[k..k+3]]
    vmulpd  %ymm3, %ymm1, %ymm1     # val * x[col]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %r11
    jmp     .Lvec_test
.Lvec_done:

    # ---- horizontal reduction of ymm0 into low double of xmm0 ----
    vextractf128 $1, %ymm0, %xmm1   # high two lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # two partial sums in xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1   # high element -> low slot
    vaddsd  %xmm1, %xmm0, %xmm0     # vector-part total (starts at +0.0)

    # ---- scalar remainder loop: while (k < b), 0..3 elements ----
.Lscalar_test:
    cmpq    %rax, %r11
    jge     .Lscalar_done
    movq    (%rcx,%r11,8), %rsi     # col[k]
    vmovsd  (%r9,%rsi,8), %xmm1     # x[col[k]]
    vmulsd  (%r8,%r11,8), %xmm1, %xmm1   # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    jmp     .Lscalar_test
.Lscalar_done:

    vmovsd  %xmm0, (%r10)           # y[i] = s
    addq    $8, %r10                # advance y pointer
    addq    $8, %rdx                # advance to rowptr[i+1]/[i+2]
    subq    $1, %rdi                # rows remaining--
    jnz     .Lrow_loop

    vzeroupper                      # leave AVX state before returning
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
