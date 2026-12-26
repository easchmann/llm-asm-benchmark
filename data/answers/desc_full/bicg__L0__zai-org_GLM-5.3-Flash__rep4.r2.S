# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s[0..m-1] = 0
#   for i in 0..n-1:
#     q[i] = sum_j A[i*m + j] * p[j]
#     s[j] += r[i] * A[i*m + j]
#
# A is n x m, row-major. System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX / AVX2 only (no AVX-512, no FMA3 instructions).
#
# Note: VEX.128-encoded xmm instructions zero the upper 128 bits of the
# destination ymm register, so the horizontal reduction of q's 4-lane
# accumulator must be finished (extract + low-xmm adds) BEFORE the scalar
# tail sum is folded in.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register map:
    #   r12 = m
    #   r13 = n
    #   r14 = A (current row pointer)
    #   rbx = s
    #   rbp = q
    #   r15 = p
    #   r8  = r
    #   rax = i, rcx = j, rdi/rsi = row/p cursors, ymm0 = r[i] broadcast
    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rdx, %r14              # A
    mov     %rcx, %rbx              # s
    mov     %r8,  %rbp              # q
    mov     %r9,  %r15              # p
    mov     56(%rsp), %r8           # r  (7th arg: at entry rsp+8, after 6 pushes = 48)

    # ---------------- zero s[0 .. m-1] ----------------
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r12, %rax
    mov     %rbx, %rdi
.Lzero_vec:
    cmp     $4, %rax
    jl      .Lzero_tail
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    sub     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     $2, %rax
    jl      .Lzero_one
    vmovups %xmm0, (%rdi)           # store 2 zeros
    add     $16, %rdi
    sub     $2, %rax
.Lzero_one:
    test    %rax, %rax
    jz      .Lzero_done
    vmovsd  %xmm0, (%rdi)           # store last zero
.Lzero_done:

    # ---------------- main loop over i ----------------
    xorl    %eax, %eax              # i = 0
.Li_loop:
    vmovsd  (%r8,%rax,8), %xmm0     # xmm0 low lane = r[i]
    vbroadcastsd %xmm0, %ymm0       # all 4 lanes = r[i]

    # ---- q[i] = sum_j A[i*m + j] * p[j] ----
    vpxor   %ymm1, %ymm1, %ymm1     # 4-lane accumulator
    mov     %r12, %rcx              # j = m
    mov     %r14, %rdi              # row pointer
    mov     %r15, %rsi              # p pointer
    vpxor   %xmm4, %xmm4, %xmm4     # scalar tail accumulator (zeroed each i)
.Ldot_vec:
    cmp     $4, %rcx
    jl      .Ldot_tail
    vmovupd (%rdi), %ymm2           # A[row + j .. j+3]
    vmovupd (%rsi), %ymm3           # p[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2     # ymm2 = A * p
    vaddpd  %ymm2, %ymm1, %ymm1     # acc += prod
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Ldot_vec
.Ldot_tail:
    test    %rcx, %rcx
    jz      .Ldot_hsum
.Ldot_tloop:
    vmovsd  (%rdi), %xmm2           # A[row + j]
    vmulsd  (%rsi), %xmm2, %xmm2    # A[row + j] * p[j]
    vaddsd  %xmm2, %xmm4, %xmm4     # tail acc += prod
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Ldot_tloop
.Ldot_hsum:
    # Horizontal reduction of the 4-lane accumulator. All of these are
    # VEX.128 ops that zero the upper 128 bits of their destination, so
    # they must be done BEFORE anything else needs ymm1's high lane.
    # ymm1 is only reused as {} so its layout is free after extraction.
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = {L2, L3}
    vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 = {L0+L2, L1+L3}
    vunpckhpd %xmm2, %xmm2, %xmm3   # xmm3 = {L1+L3, L1+L3}
    vaddsd  %xmm3, %xmm2, %xmm2     # L0+L2+L1+L3
    vaddsd  %xmm4, %xmm2, %xmm2     # fold scalar tail sum in
    vmovsd  %xmm2, (%rbp,%rax,8)    # q[i] = sum

    # ---- s[j] += r[i] * A[i*m + j] ----
    mov     %r12, %rcx              # j = m
    mov     %r14, %rdi              # row pointer
    mov     %rbx, %rsi              # s pointer
.Ls_vec:
    cmp     $4, %rcx
    jl      .Ls_tail
    vmulpd  (%rdi), %ymm0, %ymm2    # r[i] * A[row + j .. j+3]
    vaddpd  (%rsi), %ymm2, %ymm2    # += s[j .. j+3]
    vmovupd %ymm2, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Ls_vec
.Ls_tail:
    test    %rcx, %rcx
    jz      .Ls_done
.Ls_tloop:
    vmulsd  (%rdi), %xmm0, %xmm2    # r[i] * A[row + j]
    vaddsd  (%rsi), %xmm2, %xmm2    # += s[j]
    vmovsd  %xmm2, (%rsi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Ls_tloop
.Ls_done:
    lea     (%r14,%r12,8), %r14     # advance to next row (+= 8*m bytes)
    inc     %rax
    cmp     %r13, %rax
    jl      .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg
