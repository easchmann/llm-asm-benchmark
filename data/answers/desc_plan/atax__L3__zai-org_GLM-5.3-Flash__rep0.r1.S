# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Computes y = A^T * (A * x); tmp holds the intermediate A * x.
# GNU assembler, AT&T syntax, System V x86-64. AVX only (no AVX-512).

    .text
    .globl atax
    .type atax, @function

# Durable registers:
#   r14 = m, r15 = n, r13 = A base, r12 = x base, rbx = y base, r9 = tmp base
#   rdi = 8*n   (A row byte step, kept across both phases)
#   rsi = n & 3 (scalar tail count, kept across both phases)
# Per-loop scratch: rax, rdx, r10 (vector counter), r11 (row base cursor),
#                   r8 (tmp cursor), rcx (outer counter); ymm0..ymm3.

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r14                 # m
    mov  %rsi, %r15                 # n
    mov  %rdx, %r13                 # A
    mov  %rcx, %r12                 # x
    mov  %r8,  %rbx                 # y
                                    # r9 = tmp already

    mov  %r15, %rdi
    shl  $3, %rdi                   # rdi = 8*n bytes between consecutive rows
    mov  %r15, %rsi
    and  $3, %rsi                   # rsi = n % 4 (scalar tail count)

# ------------------------------------------------------------------
# Phase 1: tmp[i] = dot(A row i, x), rows accessed with unit stride
# ------------------------------------------------------------------
    mov  %r13, %r11                 # r11 = A base (advanced by 8*n per row)
    mov  %r9,  %r8                  # r8 = tmp cursor
    mov  %r14, %rcx                 # outer counter = m

.Lp1_row:
    vxorpd %ymm0, %ymm0, %ymm0      # lane sums for this row = 0
    mov  %r11, %rax                 # rax = current A row pointer
    mov  %r12, %rdx                 # rdx = x pointer
    mov  %r15, %r10
    shr  $2, %r10                   # floor(n/4) vector iterations
    test %r10, %r10
    jz   .Lp1_tail

.Lp1_v:
    vmovupd (%rax), %ymm1           # A[i][j..j+3]
    vmovupd (%rdx), %ymm2           # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # elementwise product
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate into lanes
    add  $32, %rax
    add  $32, %rdx
    dec  %r10
    jnz  .Lp1_v

.Lp1_tail:
    mov  %rsi, %r10                 # n % 4 scalar iterations
    test %r10, %r10
    jz   .Lp1_red

.Lp1_t:
    vmovsd (%rax), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0      # tail terms fold into lane 0 of ymm0
    add  $8, %rax
    add  $8, %rdx
    dec  %r10
    jnz  .Lp1_t

.Lp1_red:
    # horizontal sum of the four lane sums {s0, s1, s2, s3} in ymm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {s2, s3}
    vaddpd   %xmm1, %xmm0, %xmm0    # xmm0 = {s0+s2, s1+s3}
    vpermilpd $1, %xmm0, %xmm1      # xmm1 = {s1+s3, s0+s2} (swapped pair)
    vaddsd   %xmm1, %xmm0, %xmm0    # total = s0+s1+s2+s3
    vmovsd  %xmm0, (%r8)
    add  $8, %r8                    # next tmp element
    add  %rdi, %r11                 # next A row base
    dec  %rcx
    jnz  .Lp1_row

# ------------------------------------------------------------------
# Phase 2a: zero y (y is output only, initial contents undefined)
# ------------------------------------------------------------------
.Lzero_y:
    mov  %rbx, %rdx                 # rdx = y pointer
    vxorpd %ymm2, %ymm2, %ymm2
    mov  %r15, %r10
    shr  $2, %r10
    test %r10, %r10
    jz   .Lz_tail

.Lz_v:
    vmovupd %ymm2, (%rdx)
    add  $32, %rdx
    dec  %r10
    jnz  .Lz_v

.Lz_tail:
    mov  %rsi, %r10
    test %r10, %r10
    jz   .Lp2_init

.Lz_t:
    movq $0, (%rdx)
    add  $8, %rdx
    dec  %r10
    jnz  .Lz_t

# ------------------------------------------------------------------
# Phase 2b: y[j] += tmp[i] * A[i][j], for i = 0..m-1
# ------------------------------------------------------------------
.Lp2_init:
    mov  %r13, %r11                 # A base
    mov  %r9,  %r8                  # tmp cursor
    mov  %r14, %rcx                 # outer counter = m
    test %rcx, %rcx
    jz   .Ldone

.Lp2_row:
    vbroadcastsd (%r8), %ymm3       # ymm3 = tmp[i] in all four lanes
    mov  %r11, %rax                 # rax = current A row pointer
    mov  %rbx, %rdx                 # rdx = y pointer
    mov  %r15, %r10
    shr  $2, %r10
    test %r10, %r10
    jz   .Lp2_tail

.Lp2_v:
    vmovupd (%rdx), %ymm2           # y[j..j+3]
    vmovupd (%rax), %ymm1           # A[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm1     # tmp[i] * A[i][j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add  $32, %rax
    add  $32, %rdx
    dec  %r10
    jnz  .Lp2_v

.Lp2_tail:
    mov  %rsi, %r10
    test %r10, %r10
    jz   .Lp2_next

.Lp2_t:
    vmovsd (%rax), %xmm1
    vmulsd %xmm1, %xmm3, %xmm1      # low lane of ymm3 holds scalar tmp[i]
    vmovsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    add  $8, %rax
    add  $8, %rdx
    dec  %r10
    jnz  .Lp2_t

.Lp2_next:
    add  $8, %r8                    # next tmp element
    add  %rdi, %r11                 # next A row base
    dec  %rcx
    jnz  .Lp2_row

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size atax, .-atax
