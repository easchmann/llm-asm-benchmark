# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# AVX (no AVX-512, no function calls).

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # r is the 7th argument: after 5 pushes, it lives at 40+8 = 48(%rsp)
    mov     48(%rsp), %r15          # r15 = r

    mov     %rdi, %r13              # r13 = m
    mov     %rsi, %r14              # r14 = n
    mov     %rcx, %r12              # r12 = s (base pointer, rcx mutates below)

    #-----------------------------------------------------------------
    # s[i] = 0.0 for i in [0, m)
    #-----------------------------------------------------------------
    vpxor   %xmm5, %xmm5, %xmm5     # zero (and clear upper half of ymm5)
    mov     %r13, %r10              # r10 = remaining count
.Lzero_vec:
    cmp     $4, %r10
    jl      .Lzero_tail
    vmovupd %ymm5, (%rcx)
    add     $32, %rcx
    sub     $4, %r10
    jmp     .Lzero_vec
.Lzero_tail:
    test    %r10, %r10
    jz      .Lzero_done
    vmovsd  %xmm5, (%rcx)
    add     $8, %rcx
    dec     %r10
    jmp     .Lzero_tail
.Lzero_done:

    #-----------------------------------------------------------------
    # main loop over rows i in [0, n)
    #-----------------------------------------------------------------
    xor     %esi, %esi              # rsi = i
.Liloop:
    # rax = &A[i*m]  (row-major, m doubles per row)
    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%rdx,%rax,8), %rax

    vbroadcastsd (%r15,%rsi,8), %ymm0   # ymm0 = r[i] in all lanes

    vpxor   %xmm1, %xmm1, %xmm1     # xmm1/ymm1 = q accumulator (starts at 0)

    mov     %r13, %r10              # r10 = j remaining
    mov     %r12, %rbx              # rbx = &s[j]
    mov     %r9,  %r11              # r11 = &p[j]

    #---- vector inner loop: 4 doubles at a time ---------------------
.Lvloop:
    cmp     $4, %r10
    jl      .Lvtail
    vmovupd (%rax), %ymm2               # ymm2 = A[i*m + j .. j+3]
    vmulpd  %ymm0, %ymm2, %ymm3         # ymm3 = r[i] * A[...]
    vaddpd  (%rbx), %ymm3, %ymm4        # ymm4 = s[j..j+3] + r[i]*A[...]
    vmovupd %ymm4, (%rbx)               # store back to s[j..j+3]
    vmulpd  (%r11), %ymm2, %ymm3        # ymm3 = A[...] * p[j..j+3]
    vaddpd  %ymm3, %ymm1, %ymm1         # accumulate into q acc
    add     $32, %rax
    add     $32, %rbx
    add     $32, %r11
    sub     $4, %r10
    jmp     .Lvloop

    #---- scalar tail: 1 double at a time ----------------------------
.Lvtail:
    test    %r10, %r10
    jz      .Lvdone
    vmovsd  (%rax), %xmm2               # xmm2 = A[i*m + j]
    vmulsd  %xmm0, %xmm2, %xmm3         # xmm3 = r[i] * A[i*m + j]
    vmovsd  (%rbx), %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbx)               # s[j] += r[i]*A[i*m + j]
    vmovsd  (%r11), %xmm4               # xmm4 = p[j]
    vmulsd  %xmm2, %xmm4, %xmm4         # xmm4 = A[i*m + j] * p[j]
    vaddsd  %xmm4, %xmm1, %xmm1         # accumulate into q acc
    add     $8, %rax
    add     $8, %rbx
    add     $8, %r11
    dec     %r10
    jmp     .Lvtail

    #---- horizontal sum of the q accumulator -> q[i] ----------------
.Lvdone:
    vextractf128 $1, %ymm1, %xmm2       # xmm2 = [a2, a3]
    vaddpd  %xmm2, %xmm1, %xmm1         # xmm1 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm1, %xmm2          # xmm2 = [a1+a3, a0+a2]
    vaddsd  %xmm2, %xmm1, %xmm1         # xmm1 lane0 = full sum
    vmovsd  %xmm1, (%r8,%rsi,8)         # q[i] = sum

    inc     %rsi
    cmp     %r14, %rsi
    jb      .Liloop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   bicg, .-bicg
