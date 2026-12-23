/*
 * bicg - Compute s = A^T * r and q = A * p
 * 
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 * 
 * A is n x m matrix (row-major), s and p have length m, q and r have length n.
 * Uses AVX2 (256-bit) for vectorization.
 */
.section .text
.globl bicg
.type bicg, @function
bicg:
    .cfi_startproc
    /* Load 7th argument (r) from stack */
    movq    8(%rsp), %r10             # r vector

    /* Save callee-saved registers */
    pushq   %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16
    pushq   %r15
    .cfi_def_cfa_offset 24
    .cfi_offset %r15, -24

    /* Compute constants from m (in %rdi) */
    movq    %rdi, %r12                # row_stride = m
    salq    $3, %r12                  # row_stride *= 8 (bytes per row)
    movq    %rdi, %r15
    shrq    $2, %r15                  # r15 = m/4 (vector iterations per row)
    andq    $3, %rdi                  # rdi = m % 4 (remainder elements)

    /* Registers now:
     * %rsi = n (row count)
     * %rdx = current row of A (starts at A, advanced by row_stride each row)
     * %rcx = s (base)
     * %r8  = q (base, advanced each row)
     * %r9  = p (base)
     * %r10 = r (base, advanced each row)
     * %r11 = vector loop counter (reloaded each row)
     * %r12 = row_stride (bytes)
     * %r15 = vector_count (constant)
     * %rdi = remainder (constant)
     * %rax = byte offset within row
     */

.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0       # q accumulator = 0
    vmovsd  (%r10), %xmm1             # load r[i]
    vbroadcastsd %xmm1, %ymm1         # broadcast r[i] to all lanes

    movq    %r15, %r11                # vector_count
    xorq    %rax, %rax                # byte offset = 0
    testq   %r11, %r11
    jz      .Lcleanup

.Lvec_loop:
    vmovupd (%rdx, %rax), %ymm2       # load 4 doubles from A
    vmovupd (%r9, %rax), %ymm3        # load 4 doubles from p
    vfmadd132pd %ymm2, %ymm3, %ymm0   # q_acc += A * p

    vmovupd (%rcx, %rax), %ymm4       # load 4 doubles from s
    vfmadd132pd %ymm2, %ymm1, %ymm4   # s_vec += A * r_i
    vmovupd %ymm4, (%rcx, %rax)       # store back to s

    addq    $32, %rax                 # next 4 doubles (32 bytes)
    decq    %r11
    jnz     .Lvec_loop

.Lcleanup:
    movq    %rdi, %r11                # remainder count
    testq   %r11, %r11
    jz      .Lrow_done

    vxorpd  %xmm5, %xmm5, %xmm5       # remainder accumulators (lanes 0,1)
    vxorpd  %xmm6, %xmm6, %xmm6       # remainder accumulator (lane 2)

    cmpq    $1, %r11
    jl      .Ladd_remainder

    /* remainder >= 1 */
    vmovsd  (%rdx, %rax), %xmm2       # A_val
    vmovsd  (%r9, %rax), %xmm3        # p_val
    vmulsd  %xmm3, %xmm2, %xmm2       # product
    vmovsd  %xmm2, %xmm5              # store in lane 0

    vmovsd  (%rcx, %rax), %xmm7       # s_val
    vmulsd  %xmm1, %xmm2, %xmm2       # A_val * r_i
    vaddsd  %xmm2, %xmm7, %xmm7       # s_val += A_val * r_i
    vmovsd  %xmm7, (%rcx, %rax)       # store s_val

    cmpq    $2, %r11
    jl      .Ladd_remainder

    addq    $8, %rax
    vmovsd  (%rdx, %rax), %xmm2
    vmovsd  (%r9, %rax), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vinsertsd $1, %xmm2, %xmm5, %xmm5 # store in lane 1

    vmovsd  (%rcx, %rax), %xmm7
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx, %rax)

    cmpq    $3, %r11
    jl      .Ladd_remainder

    addq    $8, %rax
    vmovsd  (%rdx, %rax), %xmm2
    vmovsd  (%r9, %rax), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm6              # store in lane 0 of xmm6 (lane 2 of ymm)

    vmovsd  (%rcx, %rax), %xmm7
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx, %rax)

.Ladd_remainder:
    vaddpd  %xmm5, %xmm0, %xmm0       # add lanes 0,1 to q_acc
    vextractf128 $1, %ymm0, %xmm7     # extract high 128 bits (lanes 2,3)
    vaddsd  %xmm6, %xmm7, %xmm7       # add lane 2
    vinsertf128 $1, %xmm7, %ymm0, %ymm0 # merge back

.Lrow_done:
    /* Horizontal sum of ymm0 -> q[i] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)              # store q[i]

    /* Advance to next row */
    addq    %r12, %rdx                # next row of A
    addq    $8, %r10                  # next r element
    addq    $8, %r8                   # next q element
    decq    %rsi
    jnz     .Louter

.Lend:
    popq    %r15
    .cfi_def_cfa_offset 16
    popq    %r12
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size bicg, .-bicg
