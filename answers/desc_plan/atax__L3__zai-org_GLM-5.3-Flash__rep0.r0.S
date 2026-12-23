# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Computes y = A^T * (A * x), using tmp for the intermediate A*x.
# GNU assembler, AT&T syntax, System V x86-64. AVX only (no AVX-512).

    .text
    .globl atax
    .type atax, @function

# Register map (durable):
#   r14 = m
#   r15 = n
#   r13 = A base
#   r12 = x base
#   rbx = y base
#   r9  = tmp base
#   rdi = row byte step = 8*n
#   rsi = scalar-tail count = n & 3
# Scratch per loop: rax, rdx, r11, r8, rcx, r10; ymm0..ymm3.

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
    shl  $3, %rdi                   # rdi = 8*n (byte step between rows)
    mov  %r15, %rsi
    and  $3, %rsi                   # rsi = n & 3 (scalar tail count)

# ------------------------------------------------------------------
# Phase 1: tmp[i] = dot(A row i, x)
# ------------------------------------------------------------------
    mov  %r13, %r11                 # r11 = current row base (incremented by 8*n)
    mov  %r9,  %r8                  # r8 = tmp cursor
    mov  %r14, %rcx                 # outer counter = m
    test %rcx, %rcx
    jz   .Lzero_y

.Lp1_outer:
    vxorpd %xmm0, %xmm0, %xmm0      # row accumulator = 0 (zeroes all of ymm0)
    mov  %r11, %rax                 # rax = A row pointer
    mov  %r12, %rdx                 # rdx = x pointer
    mov  %r15, %r10
    shr  $2, %r10                   # floor(n/4) vector iterations
    test %r10, %r10
    jz   .Lp1_tail

.Lp1_vec:
    vmovupd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add  $32, %rax
    add  $32, %rdx
    dec  %r10
    jnz  .Lp1_vec

.Lp1_tail:
    mov  %rsi, %r10
    test %r10, %r10
    jz   .Lp1_red

.Lp1_tail_loop:
    vmovsd (%rax), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add  $8, %rax
    add  $8, %rdx
    dec  %r10
    jnz  .Lp1_tail_loop

.Lp1_red:
    vhaddpd %ymm0, %ymm0, %ymm0     # lane0 = a0+a1, lane2 = a2+a3
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = a2+a3
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = a0+a1+a2+a3
    vmovsd  %xmm0, (%r8)
    add  $8, %r8                    # next tmp element
    add  %rdi, %r11                 # next A row base
    dec  %rcx
    jnz  .Lp1_outer

# ------------------------------------------------------------------
# Phase 2, step A: zero y (y is output only)
# ------------------------------------------------------------------
.Lzero_y:
    mov  %rbx, %rdx                 # rdx = y pointer
    mov  %r15, %r10
    shr  $2, %r10
    vxorpd %ymm2, %ymm2, %ymm2
    test %r10, %r10
    jz   .Lz_tail

.Lz_vec:
    vmovupd %ymm2, (%rdx)
    add  $32, %rdx
    dec  %r10
    jnz  .Lz_vec

.Lz_tail:
    mov  %rsi, %r10
    test %r10, %r10
    jz   .Lp2_init

.Lz_tail_loop:
    vmovsd %xmm2, (%rdx)            # low lane of ymm2 is zero
    add  $8, %rdx
    dec  %r10
    jnz  .Lz_tail_loop

# ------------------------------------------------------------------
# Phase 2, step B: y += tmp[i] * A row i, for i = 0..m-1
# ------------------------------------------------------------------
.Lp2_init:
    mov  %r13, %r11                 # r11 = current row base
    mov  %r9,  %r8                  # r8 = tmp cursor
    mov  %r14, %rcx                 # outer counter = m
    test %rcx, %rcx
    jz   .Ldone

.Lp2_outer:
    vbroadcastsd (%r8), %ymm3       # ymm3 = tmp[i] in all lanes (low lane scalar)
    mov  %r11, %rax                 # rax = A row pointer
    mov  %rbx, %rdx                 # rdx = y pointer
    mov  %r15, %r10
    shr  $2, %r10
    test %r10, %r10
    jz   .Lp2_tail

.Lp2_vec:
    vmovupd (%rdx), %ymm2
    vmulpd (%rax), %ymm3, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add  $32, %rax
    add  $32, %rdx
    dec  %r10
    jnz  .Lp2_vec

.Lp2_tail:
    mov  %rsi, %r10
    test %r10, %r10
    jz   .Lp2_next

.Lp2_tail_loop:
    vmovsd (%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1      # tmp[i] held scalar in low lane of ymm3
    vmovsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    add  $8, %rax
    add  $8, %rdx
    dec  %r10
    jnz  .Lp2_tail_loop

.Lp2_next:
    add  $8, %r8                    # next tmp element
    add  %rdi, %r11                 # next A row base
    dec  %rcx
    jnz  .Lp2_outer

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size atax, .-atax
