# gemver — x86-64 System V, GNU assembler (AT&T syntax)
# Uses plain AVX (256-bit). No AVX-512, no FMA instructions.
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# A is n x n row-major: A[i][j] = A[i*n + j].
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * A[j][i] * y[j]        (accumulated over j)
#   3) x[i]    += z[i]
#   4) w[i]    += alpha * A[i][j] * x[j]       (accumulated over j)
#
# All loop counters and index registers are used as full 64-bit regs.

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp                     # locals: 0(%rsp)=alpha, 8(%rsp)=beta

    vmovsd  %xmm0, (%rsp)                 # save alpha
    vmovsd  %xmm1, 8(%rsp)                # save beta (frees xmm0/xmm1 as scratch)

    mov     %rdi, %rbx                    # rbx = n
    mov     %rsi, %r12                    # r12 = A
    # rdx = u1, rcx = v1, r8 = u2, r9 = v2 (already in registers)

# ------------------------------------------------------------------
# 1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (vectorized over j, 4 wide)
# ------------------------------------------------------------------
    xor     %esi, %esi                    # i = 0
.Lp1_row:
    cmp     %rbx, %rsi
    jge     .Lp1_done
    vbroadcastsd (%rdx,%rsi,8), %ymm2     # ymm2 = u1[i]
    vbroadcastsd (%r8,%rsi,8),  %ymm3     # ymm3 = u2[i]
    mov     %rsi, %rax
    imul    %rbx, %rax                    # rax = i*n
    lea     (%r12,%rax,8), %r10           # r10 = &A[i][0]
    xor     %edi, %edi                    # j = 0
    lea     -3(%rbx), %r15                # vector loop bound: j < n-3
.Lp1_vec:
    cmp     %r15, %rdi
    jge     .Lp1_tail
    vmulpd  (%rcx,%rdi,8), %ymm2, %ymm4   # u1[i]*v1[j..j+3]
    vmulpd  (%r9,%rdi,8),  %ymm3, %ymm5   # u2[i]*v2[j..j+3]
    vaddpd  (%r10,%rdi,8), %ymm4, %ymm4   # A[..] + u1[i]*v1[..]
    vaddpd  %ymm5, %ymm4, %ymm4           #        + u2[i]*v2[..]
    vmovupd %ymm4, (%r10,%rdi,8)
    add     $4, %rdi
    jmp     .Lp1_vec
.Lp1_tail:
    cmp     %rbx, %rdi
    jge     .Lp1_next
    vmulsd  (%rcx,%rdi,8), %xmm2, %xmm4   # u1[i]*v1[j]
    vmulsd  (%r9,%rdi,8),  %xmm3, %xmm5   # u2[i]*v2[j]
    vaddsd  (%r10,%rdi,8), %xmm4, %xmm4   # A[i][j] + u1[i]*v1[j]
    vaddsd  %xmm5, %xmm4, %xmm4           #        + u2[i]*v2[j]
    vmovsd  %xmm4, (%r10,%rdi,8)
    inc     %rdi
    jmp     .Lp1_tail
.Lp1_next:
    inc     %rsi
    jmp     .Lp1_row
.Lp1_done:

# ------------------------------------------------------------------
# 2) x[i] += beta * A[j][i] * y[j]
#    Loop j outer, i inner (vectorized 4 wide): A rows and x are read
#    sequentially. Per element the update order is exactly
#    x[i] = x[i] + (beta * A[j][i]) * y[j] for j = 0..n-1.
# ------------------------------------------------------------------
    mov     32(%rbp), %rdx                # rdx = y
    mov     24(%rbp), %r13                # r13 = x
    mov     %r12, %rsi                    # rsi = &A[j][0]
    vbroadcastsd 8(%rsp), %ymm5           # ymm5 = beta
    lea     -3(%rbx), %r15                # vector loop bound: i < n-3
    xor     %eax, %eax                    # j = 0
.Lp2_row:
    cmp     %rbx, %rax
    jge     .Lp2_done
    vbroadcastsd (%rdx), %ymm3            # ymm3 = y[j]
    xor     %ecx, %ecx                    # i = 0 (zero-extends to rcx)
.Lp2_vec:
    cmp     %r15, %rcx
    jge     .Lp2_tail
    vmovupd (%rsi,%rcx,8), %ymm2          # A[j][i..i+3]
    vmulpd  %ymm5, %ymm2, %ymm2           # * beta
    vmulpd  %ymm3, %ymm2, %ymm2           # * y[j]
    vmovupd (%r13,%rcx,8), %ymm4          # x[i..i+3]
    vaddpd  %ymm2, %ymm4, %ymm4           # x += beta*A*y
    vmovupd %ymm4, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %rbx, %rcx
    jge     .Lp2_endrow
    vmovsd  (%rsi,%rcx,8), %xmm2          # A[j][i]
    vmulsd  %xmm5, %xmm2, %xmm2           # * beta
    vmulsd  %xmm3, %xmm2, %xmm2           # * y[j]
    vaddsd  (%r13,%rcx,8), %xmm2, %xmm2   # + x[i]
    vmovsd  %xmm2, (%r13,%rcx,8)
    inc     %rcx
    jmp     .Lp2_tail
.Lp2_endrow:
    add     $8, %rdx                      # next y element
    lea     (%rsi,%rbx,8), %rsi           # next A row
    inc     %rax
    jmp     .Lp2_row
.Lp2_done:

# ------------------------------------------------------------------
# 3) x[i] += z[i]
# ------------------------------------------------------------------
    mov     40(%rbp), %r10                # r10 = z
    mov     %rbx, %r15
    and     $-4, %r15                     # r15 = 4*(n/4) elements
    xor     %ecx, %ecx
.Lp3_vec:
    cmp     %r15, %rcx
    jge     .Lp3_tail
    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd  (%r10,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .Lp3_vec
.Lp3_tail:
    cmp     %rbx, %rcx
    jge     .Lp4_start
    vmovsd  (%r10,%rcx,8), %xmm2          # z[i]
    vaddsd  (%r13,%rcx,8), %xmm2, %xmm2   # + x[i]
    vmovsd  %xmm2, (%r13,%rcx,8)
    inc     %rcx
    jmp     .Lp3_tail

# ------------------------------------------------------------------
# 4) w[i] += alpha * sum_j A[i][j]*x[j]
#    Scalar j-chain: identical operation order to the reference loop
#    (w[i] = w[i] + (alpha*A[i][j])*x[j], j ascending). The j counter
#    is the full 64-bit rcx so it compares directly against rbx (= n).
# ------------------------------------------------------------------
.Lp4_start:
    mov     16(%rbp), %r11                # r11 = w
    vmovsd  (%rsp), %xmm7                 # alpha
    mov     %r12, %rsi                    # rsi = &A[i][0]
    xor     %edi, %edi                    # i = 0
.Lp4_row:
    cmp     %rbx, %rdi
    jge     .Lp4_done
    vmovsd  (%r11,%rdi,8), %xmm0          # w[i]
    xor     %rcx, %rcx                    # j = 0
.Lp4_j:
    cmp     %rbx, %rcx
    jge     .Lp4_store
    vmovsd  (%rsi,%rcx,8), %xmm1          # A[i][j]
    vmulsd  %xmm7, %xmm1, %xmm1           # * alpha
    vmulsd  (%r13,%rcx,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0           # w[i] += ...
    inc     %rcx
    jmp     .Lp4_j
.Lp4_store:
    vmovsd  %xmm0, (%r11,%rdi,8)
    lea     (%rsi,%rbx,8), %rsi           # next A row
    inc     %rdi
    jmp     .Lp4_row
.Lp4_done:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   gemver, .-gemver
