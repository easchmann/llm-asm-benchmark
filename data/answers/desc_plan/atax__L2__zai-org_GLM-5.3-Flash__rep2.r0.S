# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Computes y = A^T (A x), with A an m x n row-major matrix.
#
# Strategy (per plan):
#   Phase 1: tmp[i] = dot(row i of A, x), vectorized over j (unit stride).
#   Zero y, then Phase 2: y[0..n-1] += tmp[i] * row_i(A) for each i,
#   again unit stride over j (avoid strided column access).
#   AVX (256-bit) for the vector body; SSE2-style scalar (vmovsd/vmulsd/
#   vaddsd, VEX-encoded) for the tail of n mod 4 elements.
#
    .text
    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Register assignment
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %rbx          # rbx = x
    mov %r8,  %r15          # r15 = y
    mov %r9,  %r10          # r10 = tmp

    mov %rsi, %r11
    and $-4, %r11           # r11 = vlim = n & ~3 (vector element limit)

# ============================================================
# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j], for i = 0 .. m-1
# ============================================================
    xor %rdi, %rdi          # rdi = i
.Lrow1:
    mov %rdi, %rax
    imul %r13, %rax
    lea (%r14,%rax,8), %rax # rax = A + 8*n*i  (row base)

    mov %rbx, %rsi          # rsi = x pointer (reset per row)
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx          # rcx = j

.Lvec1:
    cmp %r11, %rcx
    jae .Ltail1
    vmovupd (%rax), %ymm1
    vmulpd (%rsi), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rax
    add $32, %rsi
    add $4, %rcx
    jmp .Lvec1

.Ltail1:
    vxorpd %xmm4, %xmm4, %xmm4      # scalar accumulator for tail
.Lstail1:
    cmp %r13, %rcx
    jae .Ldone1
    vmovsd (%rax), %xmm2
    vmulsd (%rsi), %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    add $8, %rax
    add $8, %rsi
    inc %rcx
    jmp .Lstail1

.Ldone1:
    # Horizontal reduction of ymm0:
    #   xmm1 = high128 + low128      -> [a0+a2, a1+a3]
    #   vhaddpd folds it to the full sum in lane 0
    vextractf128 $0x1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1      # add scalar tail sum
    vmovsd %xmm1, (%r10,%rdi,8)     # tmp[i] = result

    inc %rdi
    cmp %r12, %rdi
    jb .Lrow1

# ============================================================
# Zero-initialize y (phase 2 accumulates onto it)
# ============================================================
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r15, %rax
    xor %ecx, %ecx
.Lzero:
    cmp %r11, %rcx
    jae .Lztail
    vmovupd %ymm0, (%rax)
    add $32, %rax
    add $4, %rcx
    jmp .Lzero
.Lztail:
    cmp %r13, %rcx
    jae .Lzend
    vmovsd %xmm0, (%rax)            # low 64 bits of ymm0 are zero
    add $8, %rax
    inc %rcx
    jmp .Lztail
.Lzend:

# ============================================================
# Phase 2: y[j] += tmp[i] * A[i*n+j], for i = 0 .. m-1
# Broadcast tmp[i] once per row and sweep the row / y unit-stride.
# ============================================================
    xor %rdi, %rdi          # rdi = i
.Lrow2:
    vbroadcastsd (%r10,%rdi,8), %ymm1   # ymm1 = tmp[i] (memory form: AVX)

    mov %rdi, %rax
    imul %r13, %rax
    lea (%r14,%rax,8), %rax # rax = A + 8*n*i  (row base)

    mov %r15, %rdx          # rdx = y pointer (reset per row)
    xor %ecx, %ecx          # rcx = j

.Lvec2:
    cmp %r11, %rcx
    jae .Ltail2
    vmovupd (%rdx), %ymm2
    vmovupd (%rax), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add $32, %rax
    add $32, %rdx
    add $4, %rcx
    jmp .Lvec2

.Ltail2:
    cmp %r13, %rcx
    jae .Ldone2
    vmovsd (%rdx), %xmm2
    vmovsd (%rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3      # xmm1 still holds tmp[i]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    add $8, %rax
    add $8, %rdx
    inc %rcx
    jmp .Ltail2

.Ldone2:
    inc %rdi
    cmp %r12, %rdi
    jb .Lrow2

# ============================================================
# Epilogue
# ============================================================
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size atax, .-atax
