    .text
    .globl bicg
bicg:
    # arguments (SysV):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack = r
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx        # m
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # s
    movq    %r8,  %r14        # q
    # r9 = p
    movq    56(%rsp), %r15    # r  (stack arg: 6 pushes * 8 = 48 bytes of regs, + 8 for return address)

    # ---- zero s: length = 8*m bytes
    movq    %rbx, %rax
    shlq    $3, %rax          # bytes
    movq    %r13, %rdi
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rax, %rdx
    shrq    $5, %rdx          # count of 32-byte chunks
    jz      .Lzero_tail
.Lzero_loop:
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     .Lzero_loop
.Lzero_tail:
    andq    $31, %rax
    jz      .Lzero_done
.Lzero_tail_loop:
    movb    $0, (%rdi)
    incq    %rdi
    decq    %rax
    jnz     .Lzero_tail_loop
.Lzero_done:

    testq   %rbp, %rbp
    jz      .Lret

    xorq    %rcx, %rcx        # i = 0

.Lrow_loop:
    movq    %rcx, %rax
    imulq   %rbx, %rax        # rax = i*m
    leaq    (%r12,%rax,8), %r8   # Ai = A + (i*m)*8

    # ---- first pass: q[i] = sum_j A[i][j]*p[j]
    vxorpd  %ymm1, %ymm1, %ymm1     # acc
    xorq    %rax, %rax                # j
    movq    %rbx, %rsi
    shrq    $2, %rsi                  # chunks of 4
    jz      .Lq_tail

.Lq_loop:
    vmovupd 0(%r8,%rax,8), %ymm3
    vmovupd 0(%r9,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    decq    %rsi
    jnz     .Lq_loop

.Lq_tail:
    movq    %rbx, %rsi
    andq    $3, %rsi
    jz      .Lq_reduce
.Lq_tail_loop:
    movsd   0(%r8,%rax,8), %xmm3
    mulsd   0(%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm1
    incq    %rax
    decq    %rsi
    jnz     .Lq_tail_loop

.Lq_reduce:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    movsd   %xmm1, (%r14,%rcx,8)      # q[i] = sum

    # ---- second pass: s[j] += r[i] * A[i][j]
    movsd   (%r15,%rcx,8), %xmm6      # r[i]
    vunpcklpd %xmm6, %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6

    xorq    %rax, %rax                # j
    movq    %rbx, %rsi
    shrq    $2, %rsi
    jz      .Ls_tail

.Ls_loop:
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd 0(%r8,%rax,8), %ymm3
    vmulpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    decq    %rsi
    jnz     .Ls_loop

.Ls_tail:
    movq    %rbx, %rsi
    andq    $3, %rsi
    jz      .Ls_done
.Ls_tail_loop:
    movsd   0(%r8,%rax,8), %xmm3
    mulsd   %xmm6, %xmm3
    movsd   (%r13,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    incq    %rax
    decq    %rsi
    jnz     .Ls_tail_loop

.Ls_done:
    incq    %rcx
    cmpq    %rbp, %rcx
    jl      .Lrow_loop

.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    %rbp
    popq    %rbp
    popq    %rbx
    ret
