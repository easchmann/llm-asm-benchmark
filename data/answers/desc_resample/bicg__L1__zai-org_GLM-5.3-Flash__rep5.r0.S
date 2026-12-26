# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[j] = 0 initially, then for each row i:
#     q[i] = sum_j A[i*m+j] * p[j]
#     s[j] += r[i] * A[i*m+j]
#
# Uses only AVX (SSE2 subset for scalar tail). No AVX-512, no calls.
# GNU assembler, AT&T syntax, System V AMD64 ABI.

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

    # Register allocation:
    #   rbx = m
    #   rsi = row counter (n, counts down)
    #   rdx = row base pointer A + i*m (advanced each row)
    #   r8  = q write pointer
    #   r12 = A base
    #   r13 = s base
    #   r14 = p base
    #   r15 = r pointer
    #   rax/r9/r10 = inner-loop pointers (A elem, p elem, s elem)
    #   rcx = inner-loop counter, r11 free
    #   ymm0 = q dot-product accumulator, ymm1 = broadcast r[i]
    #   ymm2 = A vector, ymm3 = p vector, ymm4 = s vector, ymm5 = scratch

    mov     %rdi, %rbx              # m
    mov     %rdx, %r12              # A
    mov     %rcx, %r13              # s
    mov     %r9,  %r14              # p
    mov     48(%rsp), %r15          # r : 7th arg (rsp+8 at entry, +5*8 pushes)

.Lrow_loop:
    vpxor   %xmm0, %xmm0, %xmm0     # q accumulator = 0 (zeroes ymm0)
    vbroadcastsd (%r15), %ymm1      # ymm1 = r[i]
    add     $8, %r15

    mov     %rdx, %rax              # &A[i*m + 0]
    mov     %r14, %r9               # &p[0]
    mov     %r13, %r10              # &s[0]

    # ---- vector loop: 4 columns at a time ----
    mov     %rbx, %rcx
    shr     $2, %rcx                # m / 4
.Lvec_loop:
    vmovupd (%rax), %ymm2          # A[i][j..j+3]
    vmovupd (%r9),  %ymm3          # p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm5    # A * p
    vaddpd  %ymm5, %ymm0, %ymm0    # qacc += A*p
    vmovupd (%r10), %ymm4          # s[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm5    # r[i] * A
    vaddpd  %ymm5, %ymm4, %ymm4    # s + r[i]*A
    vmovupd %ymm4, (%r10)          # store s[j..j+3]
    add     $32, %rax
    add     $32, %r9
    add     $32, %r10
    dec     %rcx
    jnz     .Lvec_loop

    # ---- scalar tail: remaining m & 3 columns ----
    mov     %rbx, %rcx
    and     $3, %rcx
.Ltail_loop:
    movsd   (%rax), %xmm2           # A[i][j]
    movsd   (%r9),  %xmm3           # p[j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0            # qacc += A*p
    movsd   (%r10), %xmm4           # s[j]
    mulsd   %xmm1, %xmm2            # r[i] * A[i][j]
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r10)           # s[j] += r[i]*A[i][j]
    add     $8, %rax
    add     $8, %r9
    add     $8, %r10
    dec     %rcx
    jnz     .Ltail_loop

    # ---- horizontal sum of qacc -> q[i] ----
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0     # [q0+q2, q1+q3]
    vhaddpd %xmm0, %xmm0, %xmm0     # both lanes = total sum
    vmovsd  %xmm0, (%r8)            # q[i]
    add     $8, %r8

    # advance to next row
    lea     (%rdx,%rbx,8), %rdx     # row base += m*8
    dec     %rsi
    jnz     .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   bicg, .-bicg
