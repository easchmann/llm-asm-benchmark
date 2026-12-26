# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Core identity used: for powers of two the stencil is evaluated exactly in
# the same operand order as the C code:
#   t1 = 0.125 * ((A(i+1) - 2c) + A(i-1))
#   t2 = 0.125 * ((A(j+1) - 2c) + A(j-1))
#   t3 = 0.125 * ((A(k+1) - 2c) + A(k-1))
#   dst = ((t1 + t2) + t3) + c
# with 2*c obtained as c+c (exact). Vectors of 4 doubles (AVX) along k,
# scalar tail for the remaining 0..3 elements.

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align 8
.Lc125:
    .quad   0x3fc0000000000000      # 0.125

    .text
    .p2align 4

# ---------------------------------------------------------------------------
# Macro STENCIL src, dst :
#   dst(i,j,k) = 0.125*((src(i+1)-2src+src(i-1)) + (src(j+1)-2src+src(j-1))
#                 + (src(k+1)-2src+src(k-1))) + src(i,j,k)
# for 1 <= i,j,k <= n-2, reading src, writing dst (interior only).
#
# Register conventions on entry/exit:
#   %r8  = n            (preserved)
#   %r9  = n*n          (preserved)
#   \src = source base  (preserved)
#   \dst = dest base    (preserved)
#   %ymm15 = 0.125 broadcast (preserved)
# Internally used (all saved/restored by heat3d where needed):
#   %rax  plane base     %rbx  i counter    %rsi  row base
#   %r10  j counter      %r11 k counters    %r12  src cursor
#   %rdi  dst cursor     %rbp  jm pointer   %r14  km pointer / scratch
#   %r15  scratch / kp address
# ---------------------------------------------------------------------------
.macro STENCIL src, dst
    mov    \src, %rax
    lea    (%rax,%r9,8), %rax          # plane base of i = 1
    lea    -2(%r8), %rbx               # i loop count = n-2
1:
    mov    %rax, %rsi
    lea    (%rsi,%r8,8), %rsi          # row base of (i, j=1, 0)
    lea    -2(%r8), %r10               # j loop count = n-2
2:
    mov    %rsi, %r12
    add    $8, %r12                    # src cursor = &src(i,j,1)
    mov    %r8, %r15
    shl    $3, %r15                    # 8*n bytes (row stride)
    mov    %r12, %rbp
    sub    %r15, %rbp                  # jm pointer = &src(i,j-1,1)
    mov    %r9, %r15
    shl    $3, %r15                    # 8*n*n bytes (plane stride)
    mov    %r12, %r14
    sub    %r15, %r14                  # km pointer = &src(i-1,j,1)
    mov    %rsi, %rdi
    sub    \src, %rdi
    add    \dst, %rdi
    add    $8, %rdi                    # dst cursor = &dst(i,j,1)
    lea    -2(%r8), %r11
    shr    $2, %r11                    # (n-2)/4 vector iterations
    je     5f
3:
    vmovupd 8(%r12), %ymm0             # A(k+1)
    vmovupd -8(%r12), %ymm1            # A(k-1)
    vmovupd (%r12), %ymm2              # A(k)
    lea    (%r12,%r8,8), %r15
    vmovupd (%r15), %ymm3              # A(j+1)
    lea    (%r12,%r9,8), %r15
    vmovupd (%r15), %ymm5              # A(i+1)
    vmovupd (%rbp), %ymm4              # A(j-1)
    vmovupd (%r14), %ymm6              # A(i-1)
    vaddpd %ymm2, %ymm2, %ymm7         # 2c (exact)
    vsubpd %ymm7, %ymm0, %ymm0         # A(k+1) - 2c
    vaddpd %ymm1, %ymm0, %ymm0         # + A(k-1)
    vmulpd %ymm15, %ymm0, %ymm0        # t1 = 0.125 * ...
    vsubpd %ymm7, %ymm3, %ymm3         # A(j+1) - 2c
    vaddpd %ymm4, %ymm3, %ymm3         # + A(j-1)
    vmulpd %ymm15, %ymm3, %ymm3        # t2 = 0.125 * ...
    vsubpd %ymm7, %ymm5, %ymm5         # A(i+1) - 2c
    vaddpd %ymm6, %ymm5, %ymm5         # + A(i-1)
    vmulpd %ymm15, %ymm5, %ymm5        # t3 = 0.125 * ...
    vaddpd %ymm3, %ymm0, %ymm0         # t1 + t2
    vaddpd %ymm5, %ymm0, %ymm0         # + t3
    vaddpd %ymm2, %ymm0, %ymm0         # + c
    vmovupd %ymm0, (%rdi)
    add    $32, %r12
    add    $32, %rdi
    add    $32, %rbp
    add    $32, %r14
    dec    %r11
    jnz    3b
5:
    mov    %r8, %r15
    shl    $3, %r15                    # 8*n bytes
    mov    %r9, %rbp
    shl    $3, %rbp                    # 8*n*n bytes
    lea    -2(%r8), %r11
    and    $3, %r11                    # (n-2) & 3 scalar elements
    je     6f
4:
    movsd  8(%r12), %xmm0              # A(k+1)
    movsd  -8(%r12), %xmm1             # A(k-1)
    movsd  (%r12), %xmm2               # A(k)
    lea    (%r12,%r15,1), %r14
    movsd  (%r14), %xmm3               # A(j+1)
    mov    %r12, %r14
    sub    %r15, %r14
    movsd  (%r14), %xmm4               # A(j-1)
    lea    (%r12,%rbp,1), %r14
    movsd  (%r14), %xmm5               # A(i+1)
    mov    %r12, %r14
    sub    %rbp, %r14
    movsd  (%r14), %xmm6               # A(i-1)
    addsd  %xmm2, %xmm2                # 2c
    movsd  %xmm0, %xmm7
    subsd  %xmm2, %xmm7
    addsd  %xmm1, %xmm7
    mulsd  %xmm15, %xmm7               # t1
    movsd  %xmm3, %xmm0
    subsd  %xmm2, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm15, %xmm0               # t2
    movsd  %xmm5, %xmm1
    subsd  %xmm2, %xmm1
    addsd  %xmm6, %xmm1
    mulsd  %xmm15, %xmm1               # t3
    addsd  %xmm0, %xmm7                # t1 + t2
    addsd  %xmm1, %xmm7                # + t3
    addsd  %xmm2, %xmm7                # + c
    movsd  %xmm7, (%rdi)
    add    $8, %r12
    add    $8, %rdi
    dec    %r11
    jnz    4b
6:
    lea    (%rsi,%r8,8), %rsi          # next row (j+1)
    dec    %r10
    jnz    2b
    lea    (%rax,%r9,8), %rax          # next plane (i+1)
    dec    %rbx
    jnz    1b
.endm

# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
# ---------------------------------------------------------------------------
heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %r8                   # r8 = n
    mov    %rsi, %r9
    imul   %rsi, %r9                   # r9 = n*n
    mov    %rdi, %r13                  # r13 = timestep counter
    vbroadcastsd .Lc125(%rip), %ymm15

0:
    STENCIL %rdx, %rcx                # B <- stencil(A)
    STENCIL %rcx, %rdx                # A <- stencil(B)
    dec    %r13
    jnz    0b

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size heat3d, .-heat3d
