    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# SysV AMD64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (at entry)

bicg:
    pushq   %rbx                        # save callee-saved reg

    vxorpd  %ymm0, %ymm0, %ymm0         # zero vector

    movq    %rdi, %rbx
    andq    $-4, %rbx                   # rbx = m rounded down to multiple of 4

    # ---- s[i] = 0 for i in [0, m) ----
    xorl    %eax, %eax                  # j = 0
.Lzero_vec:
    cmpq    %rbx, %rax
    jge     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jge     .Linit
.Lzero_tail_loop:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lzero_tail_loop

.Linit:
    movq    16(%rsp), %r10              # r (stack arg; +16 because of pushed rbx + ret addr)
    xorl    %r11d, %r11d                # i = 0

    # ---- outer loop over rows i in [0, n) ----
.Louter:
    cmpq    %rsi, %r11
    jge     .Ldone

    vbroadcastsd (%r10,%r11,8), %ymm1   # ymm1 = r[i] in all lanes
    vxorpd  %ymm2, %ymm2, %ymm2         # q accumulator = 0
    xorl    %eax, %eax                  # j = 0

    # ---- vectorized inner loop, 4 doubles at a time ----
.Linner_vec:
    cmpq    %rbx, %rax
    jge     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm3        # A[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4         # r[i] * A[i][j..j+3]
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4 # + s[j..j+3]
    vmovupd %ymm4, (%rcx,%rax,8)        # store s[j..j+3]
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5  # A[i][j..j+3] * p[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2         # q accumulator += 
    addq    $4, %rax
    jmp     .Linner_vec

    # ---- horizontal sum of ymm2 into low lane of xmm2 ----
.Lreduce:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # ---- scalar remainder for j in [m4, m) ----
    cmpq    %rdi, %rax
    jge     .Lstoreq
.Linner_tail:
    vmovsd  (%rdx,%rax,8), %xmm3        # A[i][j]
    vmulsd  %xmm1, %xmm3, %xmm4         # r[i] * A[i][j]
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4 # + s[j]
    vmovsd  %xmm4, (%rcx,%rax,8)        # store s[j]
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5  # A[i][j] * p[j]
    vaddsd  %xmm5, %xmm2, %xmm2         # q += 
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Linner_tail

.Lstoreq:
    vmovsd  %xmm2, (%r8,%r11,8)         # q[i] = accumulated sum

    lea     (%rdx,%rdi,8), %rdx         # advance A to next row
    incq    %r11
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
