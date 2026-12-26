# gesummv: y[i] = alpha * (A[i]·x) + beta * (B[i]·x), tmp[i] = A[i]·x
# GNU assembler, AT&T syntax, x86-64 System V, AVX (128/256-bit), no AVX-512, no calls.

    .text
    .globl gesummv
    .type gesummv, @function

# Registers:
#   xmm0,ymm0 = va0 (A accum, unrolled half 0)   ymm1 = va1 (A accum, half 1)
#   ymm2 = vb0 (B accum, half 0)                ymm3 = vb1 (B accum, half 1)
#   ymm4 = x load, ymm5/ymm6 = A/B row loads (and reduction temps)
#   xmm5/xmm6 reused later for horizontal reduction; ymm2/ymm3 reduced too.
#   xmm8 = alpha, xmm9 = beta (kept across whole function)
#   xmm10 = scalar tail accumulator for A, xmm11 = scalar tail accumulator for B
#
# Callee-saved: rbx = n, r12 = i, r13 = y walk, r14 = A row walk, r15 = B row walk
# Caller-saved: rcx = tmp walk, r8 = x base, rdx = row stride bytes,
#               r10 = n & -16, r11 = n & -8, rax = inner index j

# 8-wide body: dot products of one 8-element block of row A and row B with x
# \disp = extra byte displacement (0 for j..j+7, 64 for j+8..j+15)
.macro DOT8 disp, vac, vbc
    vmovupd \disp(%r8,%rax,8), %ymm4
    vmovupd \disp(%r14,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, \vac, \vac
    vmovupd \disp(%r15,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, \vbc, \vbc
.endm

gesummv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rsi, %r14            # A base
    mov    %rdx, %r15            # B base (save before rdx is reused)
    mov    %r9,  %r13            # y base
    mov    %rdi, %rbx            # n
    vmovaps %xmm0, %xmm8         # alpha
    vmovaps %xmm1, %xmm9         # beta
    mov    %rdi, %rdx
    shl    $3, %rdx              # row stride in bytes = n*8
    mov    %rdi, %r11
    and    $-8, %r11             # n & -8  (largest multiple of 8 <= n)
    mov    %r11, %r10
    and    $-16, %r10            # n & -16 (largest multiple of 16 <= n)
    xor    %r12d, %r12d          # i = 0

.Lrow_loop:
    vxorpd %ymm0, %ymm0, %ymm0   # va0 = 0
    vxorpd %ymm1, %ymm1, %ymm1   # va1 = 0
    vxorpd %ymm2, %ymm2, %ymm2   # vb0 = 0
    vxorpd %ymm3, %ymm3, %ymm3   # vb1 = 0
    vxorpd %xmm10, %xmm10, %xmm10 # scalar tail accum A = 0
    vxorpd %xmm11, %xmm11, %xmm11 # scalar tail accum B = 0
    xor    %eax, %eax            # j = 0

.Lvec16:
    cmp    %r10, %rax
    jae    .Lmid                 # fewer than 16 elements left in vector range
    DOT8   0,  %ymm0, %ymm2      # j   .. j+7   -> va0, vb0
    DOT8   64, %ymm1, %ymm3      # j+8 .. j+15  -> va1, vb1
    add    $16, %rax
    jmp    .Lvec16

.Lmid:
    cmp    %r11, %rax
    jae    .Ltail                # fewer than 8 elements left in vector range
    DOT8   0, %ymm0, %ymm2       # one final 8-wide block -> va0, vb0
    add    $8, %rax

.Ltail:
    cmp    %rbx, %rax
    jae    .Lrowend
    vmovsd (%r8,%rax,8), %xmm4    # x[j]
    vmovsd (%r14,%rax,8), %xmm5   # A[i][j]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm10, %xmm10
    vmovsd (%r15,%rax,8), %xmm5   # B[i][j]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm11, %xmm11
    inc    %rax
    jmp    .Ltail

.Lrowend:
    # Horizontal reduction of A accumulators + scalar A tail -> sumA (xmm5)
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm5
    vaddpd       %xmm0, %xmm5, %xmm5
    vhaddpd      %xmm5, %xmm5, %xmm5
    vaddsd       %xmm10, %xmm5, %xmm5   # sumA
    # Horizontal reduction of B accumulators + scalar B tail -> sumB (xmm6)
    vaddpd       %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd       %xmm2, %xmm6, %xmm6
    vhaddpd      %xmm6, %xmm6, %xmm6
    vaddsd       %xmm11, %xmm6, %xmm6   # sumB
    # tmp[i] = sumA   (tmp is scratch; permitted)
    vmovsd %xmm5, (%rcx)
    # y[i] = alpha*sumA + beta*sumB
    vmulsd %xmm8, %xmm5, %xmm7    # alpha * sumA
    vmulsd %xmm9, %xmm6, %xmm6    # beta * sumB
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%r13)

    # Advance row pointers and counters
    add    %rdx, %r14
    add    %rdx, %r15
    add    $8, %r13
    add    $8, %rcx
    inc    %r12
    cmp    %rbx, %r12
    jb     .Lrow_loop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gesummv, .-gesummv
