# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#     q[i] = sum_j A[i*m + j] * p[j]
#     s[j] += r[i] * A[i*m + j]   (for all j in 0..m-1)
#
# A is n x m, row-major.
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# Uses AVX / AVX2 (no AVX-512, no FMA required).

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register map:
    #   r12 = m
    #   r13 = n
    #   r14 = A (current row pointer)
    #   rbx = s
    #   r15 = q
    #   r8  = p
    #   r9  = r
    #   rax, rcx, rdx, rsi, rdi, rbp = scratch
    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rdx, %r14              # A
    mov     %rcx, %rbx              # s
    mov     %r8,  %r15              # q
    mov     %r9,  %r8               # p (q saved in r15)
    mov     56(%rsp), %r9           # r  (7th argument: at entry rsp+8,
                                    #      now rsp is 48 bytes lower)

    # ---------------- zero s[0 .. m-1] ----------------
    vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 0.0 x 4
    mov     %r12, %rax              # remaining count
    mov     %rbx, %rdi              # dest = s
.Lzero_vec:
    cmp     $4, %rax
    jl      .Lzero_tail
    vmovups %ymm0, (%rdi)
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
    # r_i -> xmm2, broadcast to all lanes of ymm2
    vmovsd  (%r9,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # ---- q[i] = dot(A row, p) ----
    vpxor   %ymm1, %ymm1, %ymm1     # qacc = 0
    mov     %r12, %rcx              # j = m
    mov     %r14, %rdi              # row pointer
    mov     %r8,  %rsi              # p pointer
.Ldot_vec:
    cmp     $4, %rcx
    jl      .Ldot_tail
    vmovups (%rdi), %ymm3           # A[row + j .. j+3]
    vmovups (%rsi), %ymm4           # p[j .. j+3]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Ldot_vec
.Ldot_tail:
    test    %rcx, %rcx
    jz      .Ldot_done
.Ldot_tail_loop:
    vmovsd  (%rdi), %xmm3
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Ldot_tail_loop
.Ldot_done:
    # horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm3   # xmm3 = {hi0, hi1}
    vaddpd  %xmm1, %xmm3, %xmm3     # xmm3 = {lo0+hi0, lo1+hi1}
    vunpckhpd %xmm3, %xmm3, %xmm4   # xmm4 = {hi, hi}
    vaddsd  %xmm4, %xmm3, %xmm3     # xmm3 = full sum
    vmovsd  %xmm3, (%r15,%rax,8)    # q[i] = sum

    # ---- s[j] += r_i * A[row + j] ----
    mov     %r12, %rcx              # j = m
    mov     %r14, %rdi              # row pointer
    mov     %rbx, %rsi              # s pointer
.Ls_vec:
    cmp     $4, %rcx
    jl      .Ls_tail
    vmovups (%rdi), %ymm3           # A[row + j .. j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # a *= r_i
    vaddpd  (%rsi), %ymm3, %ymm3    # a += s
    vmovups %ymm3, (%rsi)           # store back
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Ls_vec
.Ls_tail:
    test    %rcx, %rcx
    jz      .Ls_done
.Ls_tail_loop:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Ls_tail_loop
.Ls_done:
    # advance A row pointer: A += 8*m
    lea     (%r14,%r12,8), %r14
    inc     %rax
    cmp     %r13, %rax
    jl      .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   bicg, .-bicg
