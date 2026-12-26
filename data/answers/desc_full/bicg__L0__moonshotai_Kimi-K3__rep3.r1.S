    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 argument mapping:
#   rdi = m,  rsi = n,  rdx = A,  rcx = s,  r8 = q,  r9 = p
#   7th argument (r) is at 8(%rsp) on entry.

bicg:
    pushq   %rbx                    # preserve callee-saved; stack arg shifts by 8
    movq    16(%rsp), %r10          # r10 = r (advanced one element per row)

    movq    %rdx, %rbx              # rbx = current row pointer into A
    movq    %rdi, %rdx
    andq    $-4, %rdx               # rdx = m rounded down to a multiple of 4

    /* s[0..m-1] = 0.0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              # j = 0
.Lzero_vec:
    cmpq    %rdx, %rax
    jge     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jge     .Linit
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail

.Linit:
    movq    %rsi, %r11              # r11 = n (row countdown)
    leaq    (,%rdi,8), %rsi         # rsi = m * 8 (row stride in bytes)

    /* for (i = 0; i < n; i++) */
.Lrow:
    testq   %r11, %r11
    je      .Ldone

    vbroadcastsd (%r10), %ymm1      # ymm1 = r[i] in all four lanes
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = q[i] accumulator (4 partial sums)
    xorq    %rax, %rax              # j = 0

    /* process 4 columns per iteration */
.Lvec:
    cmpq    %rdx, %rax
    jge     .Lreduce
    vmovupd (%rbx,%rax,8), %ymm3    # a   = A[i][j .. j+3]
    vmovupd (%r9,%rax,8), %ymm4     # p[j .. j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2     # q_acc += a * p
    vmulpd  %ymm1, %ymm3, %ymm3     # r[i] * a
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)    # s[j .. j+3] += r[i] * a
    addq    $4, %rax
    jmp     .Lvec

    /* horizontal sum of ymm2 into scalar xmm2 (lane 0) */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* remaining columns (m mod 4) */
.Ltail:
    cmpq    %rdi, %rax
    jge     .Lstore
    vmovsd  (%rbx,%rax,8), %xmm3    # a = A[i][j]
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # q_acc += a * p[j]
    vmulsd  %xmm1, %xmm3, %xmm3     # r[i] * a (low lane of the broadcast)
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)    # s[j] += r[i] * a
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm2, (%r8)            # q[i] = accumulator
    addq    $8, %r8                 # advance q
    addq    $8, %r10                # advance r
    addq    %rsi, %rbx              # advance A row pointer by m doubles
    decq    %r11
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
