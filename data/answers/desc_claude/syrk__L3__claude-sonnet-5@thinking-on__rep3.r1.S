.text
.globl syrk
.type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    push    %r12
    push    %r13
    push    %r14

    xor     %r8, %r8            # i = 0
.Li_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    # A_i = A + i*m*8
    mov     %r8, %r10
    imul    %rsi, %r10
    lea     (%rcx,%r10,8), %r10

    # C row i base = C + i*n*8
    mov     %r8, %r14
    imul    %rdi, %r14
    lea     (%rdx,%r14,8), %r14

    xor     %r9, %r9            # j = 0
.Lj_loop:
    cmp     %r8, %r9
    jg      .Li_next            # j > i -> move to next i

    # A_j = A + j*m*8
    mov     %r9, %r11
    imul    %rsi, %r11
    lea     (%rcx,%r11,8), %r11

    vxorpd  %ymm4, %ymm4, %ymm4 # accumulator = 0
    xor     %r12, %r12          # k = 0
    mov     %rsi, %r13
    and     $-4, %r13           # m rounded down to multiple of 4

.Lk_vec:
    cmp     %r13, %r12
    jge     .Lk_tail
    vmovupd (%r10,%r12,8), %ymm5
    vmovupd (%r11,%r12,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    add     $4, %r12
    jmp     .Lk_vec

.Lk_tail:
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   # xmm4[0] = total sum so far

.Lk_scalar:
    cmp     %rsi, %r12
    jge     .Lk_done
    vmovsd  (%r10,%r12,8), %xmm5
    vmovsd  (%r11,%r12,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    inc     %r12
    jmp     .Lk_scalar

.Lk_done:
    vmulsd  %xmm0, %xmm4, %xmm4     # alpha * sum
    vmovsd  (%r14,%r9,8), %xmm5     # C[i*n+j]
    vmulsd  %xmm1, %xmm5, %xmm5     # beta * C[i,j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r9,8)

    inc     %r9
    jmp     .Lj_loop

.Li_next:
    inc     %r8
    jmp     .Li_loop

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size syrk, .-syrk
