# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Unit-lower-triangular scaling with accumulation, done in place on B:
#   for i = 0 .. m-1:
#     B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
#
# Rows are processed in increasing i; the sum only reads rows k > i,
# which are still unmodified, so the in-place update is safe.
#
# GNU assembler (AT&T syntax), x86-64 System V, AVX/AVX2 (no AVX-512).
# Leaf function: no calls.

    .text
    .globl trmm
    .p2align 4
    .type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15                 # rsp now 16-aligned
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)        # spill alpha to the stack
    vbroadcastsd (%rsp), %ymm15  # ymm15 = alpha in all lanes

    # Save arguments
    movq    %rdi, %rbx           # rbx = m
    movq    %rsi, %r12           # r12 = n
    movq    %rdx, %r13           # r13 = A
    movq    %rcx, %r14           # r14 = B

    # Row strides in bytes
    movq    %rbx, %rdi
    shlq    $3, %rdi             # rdi = 8*m (A row stride)
    movq    %r12, %r15
    shlq    $3, %r15             # r15 = 8*n (B row stride)

    # Per-i state
    xorq    %rax, %rax           # rax = i = 0
    movq    %r14, %r8            # r8  = prow = B row i base
    leaq    (%r13,%rdi), %r9     # r9  = aptr0 = A[1][0]
    leaq    (%r14,%r15), %r11    # r11 = pBk0 = B row (i+1) base

.Li_top:
    leaq    -1(%rbx), %rdx
    cmpq    %rdx, %rax
    jge     .Lscale              # i >= m-1 -> only final row remains

    # ---- row i: nk = m - 1 - i k-iterations, nk >= 1 ----
    xorq    %rcx, %rcx           # rcx = column byte offset within row

.Lblk_top:
    leaq    32(%rcx), %rdx
    cmpq    %r15, %rdx
    jg      .Ltail               # need a full 4-double block

    # accumulator = B[i][j..j+3]
    vmovupd (%r8,%rcx), %ymm1
    movq    %r9, %rsi            # aptr = A[(i+1)][i]
    movq    %r11, %r10           # pBk  = B row (i+1)
    movq    %rbx, %rdx
    subq    %rax, %rdx
    subq    $1, %rdx             # rdx = nk = m - 1 - i

.Lk_top:
    vbroadcastsd (%rsi), %ymm2     # a = A[k][i]
    vmovupd (%r10,%rcx), %ymm3     # B[k][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1    # acc += a * B[k]
    addq    %rdi, %rsi             # next A row
    addq    %r15, %r10             # next B row
    subq    $1, %rdx
    jne     .Lk_top

    vmulpd  %ymm15, %ymm1, %ymm1   # apply alpha
    vmovupd %ymm1, (%r8,%rcx)
    addq    $32, %rcx
    jmp     .Lblk_top

.Ltail:
    # scalar remainder columns (n mod 4), or all columns when n < 4
    cmpq    %r15, %rcx
    jae     .Lnext_i
    vmovsd  (%r8,%rcx), %xmm1
    movq    %r9, %rsi
    movq    %r11, %r10
    movq    %rbx, %rdx
    subq    %rax, %rdx
    subq    $1, %rdx

.Lk_tail_top:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%r10,%rcx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    %rdi, %rsi
    addq    %r15, %r10
    subq    $1, %rdx
    jne     .Lk_tail_top

    vmulsd  %xmm15, %xmm1, %xmm1   # xmm15 lane 0 = alpha
    vmovsd  %xmm1, (%r8,%rcx)
    addq    $8, %rcx
    jmp     .Ltail

.Lnext_i:
    addq    %r15, %r8              # prow = B row (i+1)
    addq    %rdi, %r9
    addq    $8, %r9                # aptr0 = A[(i+1)][i] -> A[(i+2)][i+1]
    leaq    (%r8,%r15), %r11       # pBk0 = B row (i+1) of new i
    incq    %rax
    jmp     .Li_top

# ---- scale row m-1 of B by alpha (empty sum) ----
# r8 already points at row m-1 (or row 0 when m == 1, since the i loop
# was skipped entirely).
.Lscale:
    xorq    %rcx, %rcx
.Lsblk:
    leaq    32(%rcx), %rdx
    cmpq    %r15, %rdx
    jg      .Lstail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rcx)
    addq    $32, %rcx
    jmp     .Lsblk
.Lstail:
    cmpq    %r15, %rcx
    jae     .Ldone
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rcx)
    addq    $8, %rcx
    jmp     .Lstail

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
