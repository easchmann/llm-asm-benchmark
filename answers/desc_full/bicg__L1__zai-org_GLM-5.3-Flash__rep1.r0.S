# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m row-major. Computes:
#   s[j] = 0 initially
#   q[i] = sum_j A[i][j] * p[j]
#   s[j] += r[i] * A[i][j]
#
# GNU assembler, AT&T syntax, System V AMD64. Uses AVX (no AVX-512).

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

    # Register assignment:
    #   r12 = m            r13 = n (rows remaining)
    #   r14 = A (current row base)   r15 = p (base)
    #   rbx = s (base)     rbp  = r (current element)
    #   rdi = q (current)  r9/rdx/rsi/rcx/rax = scratch
    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rdx, %r14              # A
    mov     %rcx, %rbx              # s
    mov     %r8,  %rdi              # q
    mov     %r9,  %r15              # p
    mov     56(%rsp), %rbp          # r  (7th argument, above return addr + 6 pushes)

    # ------------------------------------------------------------------
    # s[0..m-1] = 0
    # ------------------------------------------------------------------
    vxorpd  %xmm3, %xmm3, %xmm3     # ymm3 = all zeros (upper lanes cleared)
    mov     %r12, %rax              # counter = m
    mov     %rbx, %rcx              # walk s
.Lzero_vec:
    cmp     $4, %rax
    jl      .Lzero_tail
    vmovups %ymm3, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rax, %rax
    jz      .Lzero_done
    vmovsd  %xmm3, (%rcx)           # zero one double
    add     $8, %rcx
    dec     %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ------------------------------------------------------------------
    # Row loop
    # ------------------------------------------------------------------
.Lrow_loop:
    # ---- q[i] = sum_j A[i][j] * p[j] -------------------------------
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator
    mov     %r12, %rsi              # j counter = m
    mov     %r14, %rdx              # A row pointer
    mov     %r15, %r9               # p pointer
.Ldot_vec:
    cmp     $4, %rsi
    jl      .Ldot_tail
    vmovupd (%rdx), %ymm0
    vmovupd (%r9),  %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $32, %rdx
    add     $32, %r9
    sub     $4, %rsi
    jmp     .Ldot_vec
.Ldot_tail:
    test    %rsi, %rsi
    jz      .Ldot_done
    vmovsd  (%rdx), %xmm0
    vmulsd  (%r9),  %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    add     $8, %rdx
    add     $8, %r9
    dec     %rsi
    jmp     .Ldot_tail
.Ldot_done:
    # horizontal reduction of ymm2 -> scalar
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2     # pairwise sum of the two 128-bit halves
    vunpckhpd %xmm2, %xmm2, %xmm1   # xmm1 = high element
    vaddsd  %xmm1, %xmm2, %xmm2     # final scalar sum
    vmovsd  %xmm2, (%rdi)           # q[i] = result
    add     $8, %rdi

    # ---- s[j] += r[i] * A[i][j] ------------------------------------
    vbroadcastsd (%rbp), %ymm4      # broadcast r[i]
    mov     %r12, %rsi              # j counter = m
    mov     %rbx, %rcx              # s pointer
    mov     %r14, %rdx              # A row pointer
.Ls_vec:
    cmp     $4, %rsi
    jl      .Ls_tail
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  (%rcx), %ymm0, %ymm1
    vmovupd %ymm1, (%rcx)
    add     $32, %rdx
    add     $32, %rcx
    sub     $4, %rsi
    jmp     .Ls_vec
.Ls_tail:
    test    %rsi, %rsi
    jz      .Ls_done
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0     # low lane of ymm4 = r[i]
    vaddsd  (%rcx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rcx)
    add     $8, %rdx
    add     $8, %rcx
    dec     %rsi
    jmp     .Ls_tail
.Ls_done:
    lea     (%r14, %r12, 8), %r14   # advance A to next row (m doubles)
    add     $8, %rbp                # advance r
    dec     %r13
    jnz     .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   bicg, .-bicg
