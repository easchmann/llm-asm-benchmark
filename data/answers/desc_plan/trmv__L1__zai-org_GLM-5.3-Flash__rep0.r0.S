# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j],  L lower-triangular row-major.
# GNU assembler, AT&T syntax, System V x86-64 Linux. Requires AVX (no AVX2/AVX-512 needed).

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # Save callee-saved registers used for local state.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Register assignment (plan section 1):
    #   r14 = n                     (permanent)
    #   rbx = row base (L + i*n*8)  (advanced by row stride each row)
    #   r13 = current y pointer
    #   r12 = row stride in bytes (8*n)
    #   rax = i (outer row counter)
    #   r8  = running L pointer, r9 = running x pointer
    #   rcx = vector loop counter, r10 = scalar tail counter, r11 = row length
    #   ymm0 = vector accumulator, xmm5 = scalar tail accumulator
    movq  %rdi, %r14              # n
    movq  %rsi, %rbx              # row base starts at L
    movq  %rcx, %r13              # y pointer
    movq  %r14, %r12
    shlq  $3, %r12                # r12 = 8*n = row stride in bytes
    xorl  %eax, %eax              # i = 0

.Louter_loop:
    # Initialize per-row state: running pointers and accumulators.
    movq  %rbx, %r8               # r8 = &L[i][0]
    movq  %rdx, %r9               # r9 = &x[0]
    vxorpd %xmm0, %xmm0, %xmm0    # vector accumulator = 0 (zeroes full ymm0)
    vxorpd %xmm5, %xmm5, %xmm5    # scalar accumulator = 0

    # Row length len = i+1; vector count = len >> 2; tail count = len & 3.
    leaq  1(%rax), %r11
    movq  %r11, %rcx
    shrq  $2, %rcx
    movq  %r11, %r10
    andq  $3, %r10

    # Vector loop over groups of 4 elements (skipped when count == 0).
    testq %rcx, %rcx
    jz    .Lscalar_tail
.Lvector_loop:
    vmovupd (%r9), %ymm1          # x[j..j+3]
    vmovupd (%r8), %ymm2          # L[i][j..j+3]  (all j <= i: still lower triangle)
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq  $32, %r8
    addq  $32, %r9
    decq  %rcx
    jnz   .Lvector_loop

.Lscalar_tail:
    # Scalar tail loop over the remaining 0..3 elements.
    testq %r10, %r10
    jz    .Lreduce
.Lscalar_loop:
    vmovsd (%r9), %xmm1           # x[j]
    vmulsd (%r8), %xmm1, %xmm1    # * L[i][j]
    vaddsd %xmm1, %xmm5, %xmm5
    addq  $8, %r8
    addq  $8, %r9
    decq  %r10
    jnz   .Lscalar_loop

.Lreduce:
    # Horizontal reduction of the vector accumulator:
    #   xmm2[1] = ymm0[1];  xmm2 += ymm0 low half;  hadd gives lane sum in low lane.
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # low lane = sum of the 4 partial products
    # Fold in the scalar tail accumulator (0 when tail was empty).
    vaddsd %xmm5, %xmm2, %xmm2
    # Store y[i].
    vmovsd %xmm2, (%r13)

    # Advance: next row base (stride 8*n) and next y element; i++.
    addq  $8, %r13
    addq  %r12, %rbx
    incq  %rax
    cmpq  %r14, %rax
    jb    .Louter_loop

    vzeroupper                    # hygiene after mixing VEX and 128-bit ops
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size trmv, .-trmv
