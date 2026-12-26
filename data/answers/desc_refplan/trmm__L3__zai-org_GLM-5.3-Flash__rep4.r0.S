# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B <- alpha * (unit_lower(A)^T * B), row-major, A m x m unit
# lower triangular (diagonal treated as 1), B m x n, in place.
#
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (256-bit).
    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push   %rbx
    push   %r12

    # Broadcast alpha into all lanes of ymm0; low lane still holds alpha.
    vunpcklpd %xmm0, %xmm0, %xmm0
    vperm2f128 $0x0, %ymm0, %ymm0, %ymm0

    # r12 = n & -4  (vector column count)
    mov    %rsi, %r12
    and    $-4, %r12

    mov    %rcx, %r8                  # r8 = B + 8*n*i (row pointer, row i)
    xor    %r9,  %r9                  # r9 = i (row index of B / column of A)

.Li_loop:
    cmp    %rdi, %r9
    jae    .Ldone

    # rax = &A[i][i] = A + 8*(i*m + i); advanced by 8*m per k step.
    mov    %r9,  %rax
    imul   %rdi, %rax
    add    %r9,  %rax
    shl    $3,   %rax
    add    %rdx, %rax

    mov    %r8,  %r10                 # r10 = B row k pointer, starts at row i
    lea    1(%r9), %r11               # k = i + 1

.Lk_loop:
    cmp    %rdi, %r11
    jae    .Lk_end

    # Load A[k][i] (scalar) and broadcast it to all lanes of ymm2.
    vmovsd (%rax), %xmm2
    vbroadcastsd (%rax), %ymm2

    # Vector part: j = 0 .. r12-1 step 4
    xor    %rbx, %rbx
.Lvloop:
    cmp    %r12, %rbx
    jae    .Lscalar
    vmovupd (%r8,%rbx,8), %ymm3      # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4     # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add    $4, %rbx
    jmp    .Lvloop

    # Scalar part: j = r12 .. n-1
.Lscalar:
    cmp    %rsi, %rbx
    jae    .Lk_next
    vmovsd (%r8,%rbx,8), %xmm3
    vmovsd (%r10,%rbx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc    %rbx
    cmp    %rsi, %rbx
    jb     .Lscalar

.Lk_next:
    lea    (%rax,%rdi,8), %rax        # next A[k][i]
    lea    (%r10,%rsi,8), %r10        # next B row k
    inc    %r11
    jmp    .Lk_loop

.Lk_end:
    # Scale row i by alpha (the implicit unit diagonal contributes row i itself).
    xor    %rbx, %rbx
.Lsv:
    cmp    %r12, %rbx
    jae    .Lss
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add    $4, %rbx
    jmp    .Lsv
.Lss:
    cmp    %rsi, %rbx
    jae    .Lrow_end
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc    %rbx
    cmp    %rsi, %rbx
    jb     .Lss

.Lrow_end:
    lea    (%r8,%rsi,8), %r8          # next B row i
    inc    %r9
    jmp    .Li_loop

.Ldone:
    pop    %r12
    pop    %rbx
    vzeroupper
    ret
    .size  trmm, .-trmm
