# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# tmp[i] = sum_j A[i][j] * x[j]
# y[j]  += A[i][j] * tmp[i]   (y starts zeroed)
#
# GNU as, AT&T syntax, System V AMD64, AVX (256-bit) + SSE2-width tails.
# No AVX-512, no FMA3 assumed, no function calls.

    .text
    .globl  atax
    .p2align 4
atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # register assignment
    mov     %rsi, %r12          # r12 = n (element count)
    mov     %rdx, %r13          # r13 = A (current row base)
    mov     %rcx, %r14          # r14 = x base
    mov     %r9,  %r15          # r15 = tmp base (points at tmp[i])
    mov     %rdi, %rbx          # rbx = row counter (m)
    # r8 = y base (never clobbered; no calls occur)

    # ---------------- zero y ----------------
    vpxor   %xmm0, %xmm0, %xmm0 # ymm0 = 0.0 x 4 (and x 2)
    xor     %eax, %eax
.Lzero_vec:
    lea     4(%rax), %r10
    cmp     %r12, %r10
    jg      .Lzero_tail
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %r12, %rax
    jge     .Lzeroed
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_tail
.Lzeroed:

    # ================= outer loop over rows =================
.Lrow_loop:
    # ---- tmp[i] = sum_j A[i][j] * x[j] ----
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 main accumulator = 0
    vpxor   %xmm3, %xmm3, %xmm3     # xmm 2-wide partial accumulator
    xor     %eax, %eax              # j = 0
.Ldot_vec:
    lea     4(%rax), %r10
    cmp     %r12, %r10
    jg      .Ldot_pair
    vmovupd (%r13,%rax,8), %ymm1    # A[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Ldot_vec
.Ldot_pair:
    lea     2(%rax), %r10
    cmp     %r12, %r10
    jg      .Ldot_scalar_prep
    vmovupd (%r13,%rax,8), %xmm1
    vmovupd (%r14,%rax,8), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    add     $2, %rax
    jmp     .Ldot_pair
.Ldot_scalar_prep:
    vpxor   %xmm4, %xmm4, %xmm4     # scalar partial accumulator
.Ldot_scalar:
    cmp     %r12, %rax
    jge     .Ldot_reduce
    vmovsd  (%r13,%rax,8), %xmm1    # A[i][j]
    vmovsd  (%r14,%rax,8), %xmm2    # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    inc     %rax
    jmp     .Ldot_scalar
.Ldot_reduce:
    # horizontal sum of ymm0 (4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = total of the ymm partials
    vhaddpd %xmm3, %xmm3, %xmm3     # lane0 = p0 + p1 (2-wide partial)
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)           # store tmp[i]

    # ---- y[j] += A[i][j] * tmp[i] ----
    vbroadcastsd (%r15), %ymm3      # tmp[i] broadcast to all lanes
    xor     %eax, %eax              # j = 0
.Laxpy_vec:
    lea     4(%rax), %r10
    cmp     %r12, %r10
    jg      .Laxpy_pair
    vmovupd (%r8,%rax,8), %ymm1     # y[j..j+3]
    vmovupd (%r13,%rax,8), %ymm2    # A[i][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Laxpy_vec
.Laxpy_pair:
    lea     2(%rax), %r10
    cmp     %r12, %r10
    jg      .Laxpy_scalar
    vmovupd (%r8,%rax,8), %xmm1
    vmovupd (%r13,%rax,8), %xmm2
    vmulpd  %xmm3, %xmm2, %xmm2     # xmm3 lanes are all tmp[i]
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (%r8,%rax,8)
    add     $2, %rax
    jmp     .Laxpy_pair
.Laxpy_scalar:
    cmp     %r12, %rax
    jge     .Laxpy_done
    vmovsd  (%r8,%rax,8), %xmm1     # y[j]
    vmovsd  (%r13,%rax,8), %xmm2    # A[i][j]
    vmulsd  %xmm3, %xmm2, %xmm2     # tmp[i] is in xmm3 lane0
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    inc     %rax
    jmp     .Laxpy_scalar
.Laxpy_done:
    # advance to the next row of A (r13 += n*8) and tmp pointer (r15 += 8)
    lea     (%r13,%r12,8), %r13
    add     $8, %r15
    dec     %rbx
    jnz     .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
