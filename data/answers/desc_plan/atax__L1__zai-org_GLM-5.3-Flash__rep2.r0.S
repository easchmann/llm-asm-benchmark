# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes: y = 0; for each row i: tmp[i] = sum_j A[i][j]*x[j];
#           then y[j] += A[i][j]*tmp[i] for all j.
#
# GNU assembler, AT&T syntax, System V ABI, AVX/FMA (no AVX-512), no calls.

    .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    pushq %rbx
    pushq %r12
    pushq %r13

# Incoming:
#   rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
    movq    %rdx, %rbx          # rbx = base of current row of A
    movq    %r9,  %r12          # r12 = cursor into tmp
    # rsi = n preserved throughout, rcx = x base, r8 = y base

    vxorpd  %xmm3, %xmm3, %xmm3 # ymm3 = all-zero constant (kept for the whole function)

# ------------------------------------------------------------------
# Phase (a): zero y entirely
# ------------------------------------------------------------------
    movq    %rsi, %rax
    andq    $-4, %rax           # n & ~3
    shlq    $3, %rax            # vector part size in bytes
    leaq    (%r8,%rax), %r11    # r11 = end of vector-zeroing region
    movq    %r8, %rax
.Lzero_vec:
    cmpq    %r11, %rax
    jae     .Lzero_scalar
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    jmp     .Lzero_vec
.Lzero_scalar:
    movq    %rsi, %rdx
    andq    $3, %rdx            # number of tail elements (0..3)
    je      .Lzero_done
    movq    %r11, %rax
.Lzero_tail:
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    decq    %rdx
    jnz     .Lzero_tail
.Lzero_done:

# ------------------------------------------------------------------
# Phase (b): outer loop over rows i = 0 .. m-1
# ------------------------------------------------------------------
.Lrow_loop:
    # r11 = end pointer for the vector loops of this row:
    # rbx + (n & ~3)*8
    movq    %rsi, %r11
    andq    $-4, %r11
    shlq    $3, %r11
    addq    %rbx, %r11

    # --------------------------------------------------------------
    # (b1) tmp[i] = sum_j A[i][j] * x[j]
    # --------------------------------------------------------------
    movq    %rbx, %rax          # rax = cursor into current row of A
    movq    %rcx, %r10          # r10 = cursor into x (locked-step with rax)
    vxorpd  %xmm0, %xmm0, %xmm0 # ymm0 = vector accumulator (4 doubles)
    vxorpd  %xmm2, %xmm2, %xmm2 # xmm2 = scalar accumulator for the tail
.Ldot_vec:
    cmpq    %r11, %rax
    jae     .Ldot_scalar
    vmovupd (%rax), %ymm1
    vfmadd231pd (%r10), %ymm1, %ymm0    # ymm0 += ymm1 * x[j..j+3]
    addq    $32, %rax
    addq    $32, %r10
    jmp     .Ldot_vec
.Ldot_scalar:
    movq    %rsi, %rdx
    andq    $3, %rdx
    je      .Ldot_reduce
.Ldot_tail:
    vmovsd  (%rax), %xmm1
    vmulsd  (%r10), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    addq    $8, %rax
    addq    $8, %r10
    decq    %rdx
    jnz     .Ldot_tail
.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = {d2, d3}
    vaddpd  %xmm1, %xmm0, %xmm0         # xmm0 = {d0+d2, d1+d3}
    vunpckhpd %xmm0, %xmm0, %xmm1       # xmm1 = d1+d3
    vaddsd  %xmm1, %xmm0, %xmm0         # xmm0 = (d0+d2)+(d1+d3)
    vaddsd  %xmm2, %xmm0, %xmm0         # add scalar tail accumulator
    vmovsd  %xmm0, (%r12)               # tmp[i] = result

    # --------------------------------------------------------------
    # (b2) y[j] += A[i][j] * tmp[i],  j = 0 .. n-1
    # --------------------------------------------------------------
    vbroadcastsd (%r12), %ymm2          # ymm2 = tmp[i] in all 4 lanes
    movq    %rbx, %rax                  # rax = cursor into current row of A
    movq    %r8, %r13                   # r13 = cursor into y
.Lupd_vec:
    cmpq    %r11, %rax
    jae     .Lupd_scalar
    vmovupd (%rax), %ymm0               # A[i][j..j+3]
    vmovupd (%r13), %ymm1               # y[j..j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm1     # ymm1 += ymm0 * tmp[i]
    vmovupd %ymm1, (%r13)
    addq    $32, %rax
    addq    $32, %r13
    jmp     .Lupd_vec
.Lupd_scalar:
    movq    %rsi, %rdx
    andq    $3, %rdx
    je      .Lrow_end
.Lupd_tail:
    vmovsd  (%rax), %xmm1               # A[i][j]
    vmulsd  (%r12), %xmm1, %xmm1        # A[i][j] * tmp[i]
    vmovsd  (%r13), %xmm4               # y[j]
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13)               # store back
    addq    $8, %rax
    addq    $8, %r13
    decq    %rdx
    jnz     .Lupd_tail

.Lrow_end:
    leaq    (%rbx,%rsi,8), %rbx         # advance to next row of A (stride n*8)
    addq    $8, %r12                    # next tmp element
    decq    %rdi
    jnz     .Lrow_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.Lfunc_end:
    .size atax, .Lfunc_end-atax
