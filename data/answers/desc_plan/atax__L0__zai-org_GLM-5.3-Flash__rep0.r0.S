# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# AT&T syntax, GNU assembler, x86-64 System V Linux.
# AVX (VEX-encoded) instructions only; no AVX-512, no FMA.
#
# Register usage:
#   callee-saved:
#     rbx  - unused (pushed only as scratch/alignment, kept symmetric)
#     rbp  - base pointer of y
#     r12  - outer loop counter (m, counts down)
#     r13  - running pointer to current row of A
#     r14  - base pointer of x
#     r15  - running pointer to tmp[i]
#   caller-saved:
#     r10  - byte stride n*8 (constant for the whole outer loop)
#     rax  - pointer into current row of A
#     rsi  - pointer into x
#     rdi  - pointer into y
#     rcx  - byte counters for inner loops
#     xmm0-xmm4 / ymm0-ymm4 - accumulators and temporaries

    .text
    .globl atax
    .p2align 4
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # move arguments into preserved registers
    mov  %rdi, %r12            # m (outer loop counter)
    mov  %rsi, %r10            # n
    mov  %rdx, %r13            # A (running row pointer, starts at base)
    mov  %rcx, %r14            # x
    mov  %r8,  %rbp            # y
    mov  %r9,  %r15            # tmp (running tmp[i] pointer)

    shl  $3, %r10              # r10 = n*8 bytes (row stride / inner byte count)

    # ---------------- Phase 0: zero y ----------------
    mov  %r10, %rcx
    mov  %rbp, %rdi
    vpxor %ymm4, %ymm4, %ymm4
.Lzero_vec:
    cmp  $32, %rcx
    jb   .Lzero_tail
    vmovupd %ymm4, (%rdi)
    add  $32, %rdi
    sub  $32, %rcx
    jmp  .Lzero_vec
.Lzero_tail:
    test %rcx, %rcx
    jz   .Lzero_done
    vmovsd %xmm4, (%rdi)       # low 64 bits of ymm4 are 0.0
    add  $8, %rdi
    sub  $8, %rcx
    jmp  .Lzero_tail
.Lzero_done:

    # ---------------- Phase 1: outer loop over i ----------------
.Louter:
    # --- Inner loop A: tmp[i] = sum_j A[i*n+j] * x[j] ---
    mov  %r13, %rax            # current A row
    mov  %r14, %rsi            # x
    mov  %r10, %rcx            # n*8 bytes
    vpxor %ymm0, %ymm0, %ymm0  # vector accumulator
    vpxor %xmm3, %xmm3, %xmm3  # scalar tail accumulator
.Ldot_vec:
    cmp  $32, %rcx
    jb   .Ldot_tail
    vmovupd (%rax), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add  $32, %rax
    add  $32, %rsi
    sub  $32, %rcx
    jmp  .Ldot_vec
.Ldot_tail:
    test %rcx, %rcx
    jz   .Ldot_reduce
    vmovsd (%rax), %xmm1
    vmovsd (%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    add  $8, %rax
    add  $8, %rsi
    sub  $8, %rcx
    jmp  .Ldot_tail
.Ldot_reduce:
    # horizontal reduction: ymm0 lanes s0..s3 -> scalar
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = s2, s3
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = s0+s2, s1+s3
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = s1+s3
    vaddsd  %xmm0, %xmm1, %xmm0     # xmm0 = total
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail sum
    vmovsd  %xmm0, (%r15)           # tmp[i] = result

    # --- Inner loop B: y[j] += A[i*n+j] * tmp[i] ---
    vbroadcastsd (%r15), %ymm2      # tmp[i] replicated into 4 lanes
    mov  %r13, %rax                 # current A row
    mov  %rbp, %rdi                 # y
    mov  %r10, %rcx                 # n*8 bytes
.Laxpy_vec:
    cmp  $32, %rcx
    jb   .Laxpy_tail
    vmovupd (%rax), %ymm1
    vmulpd %ymm1, %ymm2, %ymm1
    vmovupd (%rdi), %ymm0
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi)
    add  $32, %rax
    add  $32, %rdi
    sub  $32, %rcx
    jmp  .Laxpy_vec
.Laxpy_tail:
    test %rcx, %rcx
    jz   .Laxpy_done
    vmovsd (%rax), %xmm1
    vmulsd %xmm1, %xmm2, %xmm1      # low lane of ymm2 holds tmp[i]
    vmovsd (%rdi), %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rdi)
    add  $8, %rax
    add  $8, %rdi
    sub  $8, %rcx
    jmp  .Laxpy_tail
.Laxpy_done:

    # outer loop bookkeeping
    add  %r10, %r13                 # advance to next row of A
    add  $8, %r15                   # advance running tmp pointer
    dec  %r12
    jnz  .Louter

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
