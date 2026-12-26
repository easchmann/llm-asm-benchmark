# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, L lower triangular (row-major, n x n), upper triangle ignored.
# GNU assembler, AT&T syntax, System V AMD64. Requires AVX (no AVX-512, no FMA).
#
# Bug fixed vs. previous version: the scalar tail used vaddsd (VEX.128) directly
# on the 256-bit accumulator ymm0. VEX.128 instructions zero the upper 128 bits
# of the destination YMM register, so the first vaddsd of the tail destroyed
# lanes 2-3 of ymm0 whenever the vector loop had run. Rows with both a vector
# part and a tail were wrong. Now the scalar tail accumulates into a separate
# xmm register and is merged during the horizontal reduction.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Map arguments to dedicated registers
    mov  %rsi, %rbx          # rbx = L
    mov  %rdx, %r12          # r12 = x
    mov  %rcx, %r13          # r13 = current y write pointer
    mov  %rdi, %r15          # r15 = n
    xor  %r14, %r14          # r14 = row index i = 0

.Louter:
    # rcx = L + 8 * i * n  (start of row i, element (i,0)); 64-bit arithmetic
    mov  %r14, %rax
    imul %r15, %rax          # rax = i * n
    lea  (%rbx,%rax,8), %rcx # rcx = L + 8*i*n

    # rdx = x (moving pointer into x, reset per row)
    mov  %r12, %rdx

    # m = i + 1 (row length); q = m >> 2 (vector iters), r = m & 3 (tail elems)
    lea  1(%r14), %r10       # r10 = m
    mov  %r10, %rax
    and  $3, %r10            # r10 = tail count r (0..3)
    shr  $2, %rax            # rax = vector iteration count q

    # Accumulators: ymm0 = vector part, xmm4 = scalar tail part.
    # Both VEX.128 vxorpd ops fully zero the corresponding YMM registers.
    vxorpd %xmm0, %xmm0, %xmm0
    vxorpd %xmm4, %xmm4, %xmm4

    # ---- vector part: q iterations, 4 doubles each ----
    test %rax, %rax
    jz   .Ltail
.Lvec_loop:
    vmovupd (%rcx), %ymm2          # 4 L elements (lower triangle, contiguous)
    vmovupd (%rdx), %ymm3          # 4 x elements
    vmulpd  %ymm3, %ymm2, %ymm2    # ymm2 = L * x
    vaddpd  %ymm2, %ymm0, %ymm0    # accumulate into 256-bit accumulator
    add     $32, %rcx
    add     $32, %rdx
    dec     %rax
    jnz     .Lvec_loop

    # ---- scalar tail: r iterations (0..3), accumulates into xmm4 only ----
.Ltail:
    test %r10, %r10
    jz   .Lhadd
.Ltail_loop:
    vmovsd (%rcx), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2     # xmm2 = L * x
    vaddsd %xmm2, %xmm4, %xmm4     # separate accumulator: ymm0 untouched
    add    $8, %rcx
    add    $8, %rdx
    dec    %r10
    jnz    .Ltail_loop

    # ---- horizontal reduction: 4 lane sums + tail total -> scalar ----
.Lhadd:
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = {s2, s3}
    vaddpd  %xmm1, %xmm0, %xmm0    # lane0 = s0+s2, lane1 = s1+s3
    vaddsd  %xmm4, %xmm0, %xmm0    # lane0 += scalar tail total (0 if r == 0)
    vpermilpd $1, %xmm0, %xmm2     # xmm2 = {lane1, lane0}
    vaddsd  %xmm2, %xmm0, %xmm0    # lane0 = full dot product

    # ---- store y[i], advance y pointer ----
    vmovsd %xmm0, (%r13)
    add    $8, %r13

    # next row
    inc  %r14
    cmp  %r15, %r14
    jb   .Louter

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmv, .-trmv
