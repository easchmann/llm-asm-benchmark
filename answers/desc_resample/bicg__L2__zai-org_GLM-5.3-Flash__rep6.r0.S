# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# Computes s = A^T r (length m) and q = A p (length n), where A is n x m row-major.
#
# Algorithm:
#   1) Zero s[0..m-1].
#   2) For each row i in 0..n-1: s[j] += A[i*m + j] * r[i]  (vectorized over j).
#   3) For each row i: q[i] = sum_j A[i*m + j] * p[j]       (vectorized dot product).
#
# GNU assembler, AT&T syntax, System V AMD64, AVX (no AVX-512).

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register map:
    #   %rbx = m      %r12 = n     %r13 = A      %r14 = s
    #   %r15 = q      %r10 = p     %r11 = r
    # 7th argument (r) is on the stack: 8(%rsp) on entry + 40 bytes of pushes.
    mov     %rdi, %rbx              # m
    mov     %rsi, %r12              # n
    mov     %rdx, %r13              # A
    mov     %rcx, %r14              # s
    mov     %r8,  %r15              # q
    mov     %r9,  %r10              # p (base pointer, never advanced)
    mov     48(%rsp), %r11          # r

    # ------------------------------------------------------------------
    # Zero s[0..m-1]
    # ------------------------------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0     # zero for 4-wide stores
    mov     %r14, %rsi              # walk pointer through s
    mov     %rbx, %rdx              # count = m
.Lzero:
    cmp     $4, %rdx
    jl      .Lzero_tail
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lzero
.Lzero_tail:
    test    %rdx, %rdx
    jle     .Lzero_done
.Lzt:
    movq    $0, (%rsi)
    add     $8, %rsi
    dec     %rdx
    jnz     .Lzt
.Lzero_done:

    # ------------------------------------------------------------------
    # s = A^T r : for each row i, s += A_row(i) * r[i]
    # ------------------------------------------------------------------
    xor     %ecx, %ecx              # i = 0
.Lsi:
    cmp     %r12, %rcx
    jge     .Ls_done
    vbroadcastsd (%r11,%rcx,8), %ymm1   # ymm1 = r[i] in all lanes
    mov     %rcx, %rax
    imul    %rbx, %rax              # rax = i * m
    lea     (%r13,%rax,8), %rdi     # rdi = &A[i*m]
    mov     %r14, %rsi              # rsi = &s[0]
    mov     %rbx, %rdx              # rdx = m
.Lsinner:
    cmp     $4, %rdx
    jl      .Lstail
    vmulpd  (%rdi), %ymm1, %ymm3    # row block * r[i]
    vaddpd  (%rsi), %ymm3, %ymm3    # += s block
    vmovupd %ymm3, (%rsi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rdx
    jmp     .Lsinner
.Lstail:
    test    %rdx, %rdx
    jle     .Lsnext
.Lst:
    vmulsd  (%rdi), %xmm1, %xmm3    # low lane of ymm1 holds r[i]
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rdx
    jnz     .Lst
.Lsnext:
    inc     %rcx
    jmp     .Lsi
.Ls_done:

    # ------------------------------------------------------------------
    # q = A p : q[i] = dot(A_row(i), p)
    # ------------------------------------------------------------------
    xor     %ecx, %ecx              # i = 0
.Lqi:
    cmp     %r12, %rcx
    jge     .Lq_done
    mov     %rcx, %rax
    imul    %rbx, %rax              # rax = i * m
    lea     (%r13,%rax,8), %rdi     # rdi = &A[i*m]
    mov     %r10, %r8               # r8 = advancing pointer into p (reset per row)
    mov     %rbx, %rdx              # rdx = m
    vpxor   %xmm2, %xmm2, %xmm2     # ymm2 = accumulator (all lanes zero)
.Lqinner:
    cmp     $4, %rdx
    jl      .Lqtail
    vmovupd (%r8), %ymm3
    vmulpd  (%rdi), %ymm3, %ymm3    # A block * p block
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $32, %rdi
    add     $32, %r8
    sub     $4, %rdx
    jmp     .Lqinner
.Lqtail:
    test    %rdx, %rdx
    je      .Lqfit
.Lqt:
    vmovsd  (%r8), %xmm3
    vmulsd  (%rdi), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # preserves upper lanes of accumulator
    add     $8, %rdi
    add     $8, %r8
    dec     %rdx
    jnz     .Lqt
.Lqfit:
    # horizontal sum of ymm2 -> scalar in xmm2[63:0]
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = lanes 2,3
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [x0+x2, x1+x3]
    vunpckhpd %xmm2, %xmm2, %xmm3   # xmm3 = [x1+x3, x1+x3]
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2[63:0] = full sum
    vmovsd  %xmm2, (%r15,%rcx,8)    # q[i] = result
    inc     %rcx
    jmp     .Lqi
.Lq_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.Lend:
    .size   bicg, .Lend-bicg
