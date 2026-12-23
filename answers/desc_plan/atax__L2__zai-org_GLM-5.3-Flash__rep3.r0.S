# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# Computes y = A^T (A x):
#   Phase 1: tmp[i] = dot(A row i, x)          for i = 0..m-1
#   Phase 2: y = 0; y[j] += tmp[i]*A[i,j]      for i = 0..m-1, j = 0..n-1
#
# GNU assembler, AT&T syntax, System V ABI. Uses AVX (256-bit, VEX-encoded
# only) plus scalar SSE2 ops; no AVX-512, no calls.

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp            # [rsp..rsp+31]: scratch for horizontal
                                # reduction; [rsp+32]: saved copy of m

    # Argument homes:
    #   rbx = m (loop counter, reloaded per phase), rbp = n,
    #   r12 = A, r13 = x, r14 = y, r15 = tmp
    mov     %rdi, %rbx
    mov     %rbp, %rbp_dummy_placeholder   # (removed below)
.Lprologue_fixup:
    mov     %rsi, %rbp           # n
    mov     %rdx, %r12           # A
    mov     %rcx, %r13           # x
    mov     %r8,  %r14           # y
    mov     %r9,  %r15           # tmp
    mov     %rdi, 32(%rsp)       # save m

    # rax = n*8  (row stride of A in bytes), recomputed once per phase
    mov     %rbp, %rax
    shl     $3, %rax

# ---------------------------------------------------------------- Phase 1
#   tmp[i] = sum_j A[i,j]*x[j]
    mov     %r15, %r10           # current tmp slot
    mov     %r12, %rdi           # current A row start
.Lrow1:
    mov     %rdi, %rsi           # advancing A-row pointer
    mov     %r13, %r11           # advancing x pointer

    # Vector part: nc = n >> 2 blocks of 4 doubles
    mov     %rbp, %rcx
    shr     $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0  # vector accumulator
    test    %rcx, %rcx
    jz      .Ltail1
.Lvec1:
    vmovupd (%r11), %ymm2        # x[j..j+3]
    vmovupd (%rsi), %ymm1        # A[i,j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3  # A*x
    vaddpd  %ymm3, %ymm0, %ymm0  # accumulate
    add     $32, %r11
    add     $32, %rsi
    dec     %rcx
    jnz     .Lvec1

.Ltail1:
    # Scalar tail: tc = n & 3 elements (pointers already advanced)
    vxorpd  %xmm1, %xmm1, %xmm1  # tail accumulator
    mov     %rbp, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .Lred1
.Ltailloop1:
    vmovsd  (%r11), %xmm2        # x[j]
    vmovsd  (%rsi), %xmm3        # A[i,j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    add     $8, %r11
    add     $8, %rsi
    dec     %rdx
    jnz     .Ltailloop1

.Lred1:
    # Horizontal reduction: ymm0 via 32-byte unaligned scratch, + tail sum
    vmovupd %ymm0, (%rsp)
    movsd   (%rsp), %xmm0
    addsd   8(%rsp), %xmm0
    addsd   16(%rsp), %xmm0
    addsd   24(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    vmovsd  %xmm0, (%r10)        # tmp[i]

    add     %rax, %rdi           # next A row
    add     $8, %r10             # next tmp slot
    dec     %rbx
    jnz     .Lrow1

# ------------------------------------------------------------- Zero y
#   y is output only; zero all n elements before accumulation.
    mov     %r14, %rsi
    mov     %rbp, %rcx
    shr     $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    test    %rcx, %rcx
    jz      .Lztail
.Lzvec:
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lzvec
.Lztail:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rbp, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .Lzdone
.Lzt:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rdx
    jnz     .Lzt
.Lzdone:

# ---------------------------------------------------------------- Phase 2
#   y[j] += tmp[i]*A[i,j]  for every row i
    mov     32(%rsp), %rbx       # restore m as outer loop counter
    mov     %r12, %rdi           # current A row start
    mov     %r15, %r10           # current tmp element
.Lrow2:
    mov     %r14, %rsi           # advancing y pointer
    mov     %rdi, %r11           # advancing A-row pointer
    vbroadcastsd (%r10), %ymm1   # tmp[i] in all lanes (AVX1 memory form);
                                 # its low lane xmm1 serves the scalar tail

    # Vector part: nc = n >> 2 blocks of 4 doubles
    mov     %rbp, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    jz      .Ltail2
.Lvec2:
    vmovupd (%rsi), %ymm2        # y[j..j+3]
    vmovupd (%r11), %ymm3        # A[i,j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4  # tmp[i]*A[i,j..]
    vaddpd  %ymm4, %ymm2, %ymm2  # y += ...
    vmovupd %ymm2, (%rsi)
    add     $32, %rsi
    add     $32, %r11
    dec     %rcx
    jnz     .Lvec2

.Ltail2:
    # Scalar tail: tc = n & 3 elements
    mov     %rbp, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .Ladv2
.Ltl2:
    vmovsd  (%rsi), %xmm2        # y[j]
    vmovsd  (%r11), %xmm3        # A[i,j]
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    add     $8, %r11
    dec     %rdx
    jnz     .Ltl2

.Ladv2:
    add     %rax, %rdi           # next A row
    add     $8, %r10             # next tmp element
    dec     %rbx
    jnz     .Lrow2

    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   atax, .-atax
