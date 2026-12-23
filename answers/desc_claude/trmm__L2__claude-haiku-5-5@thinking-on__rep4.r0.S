# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B, A unit lower triangular (row-major m x m),
# B row-major m x n, overwritten in place.
#
# Register usage:
#   rdi = m            rsi = scratch
#   rcx = B base       rdx = A base
#   r8  = B row stride (n*8 bytes)  == column byte limit
#   r9  = A row stride (m*8 bytes)
#   r13 = B end pointer (B + m*n*8)
#   rax = i            rbx = column byte offset
#   r10 = &B(i,0)      r14 = &A(i+1,i)
#   r11 = walking A(k,i) pointer
#   r12 = walking &B(k,0) pointer
#   ymm15 / xmm15 = alpha (broadcast)

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    vbroadcastsd %xmm0, %ymm15          # ymm15 = alpha (all lanes)

    mov     %rsi, %r8
    shl     $3, %r8                     # r8 = n*8  (B row stride / column limit)
    mov     %rdi, %r9
    shl     $3, %r9                     # r9 = m*8  (A row stride)

    mov     %rdi, %r13
    imul    %r8, %r13
    add     %rcx, %r13                  # r13 = B + m*rowstride (end)

    xor     %eax, %eax                  # i = 0

.Li:
    cmp     %rdi, %rax
    jge     .Lret

    mov     %rax, %r10
    imul    %r8, %r10
    add     %rcx, %r10                  # r10 = &B(i,0)

    # r14 = &A(i+1,i) = A + (i+1)*m*8 + i*8
    lea     1(%rax), %r14
    imul    %r9, %r14
    add     %rdx, %r14
    lea     (%r14,%rax,8), %r14

    xor     %ebx, %ebx                  # j byte offset = 0

# ---- blocks of 8 columns ----
.L8:
    lea     64(%rbx), %rsi
    cmp     %r8, %rsi
    ja      .L4
    vmovupd (%r10,%rbx), %ymm0
    vmovupd 32(%r10,%rbx), %ymm1
    mov     %r14, %r11
    lea     (%r10,%r8), %r12
.Lk8:
    cmp     %r13, %r12
    jae     .Lk8e
    vbroadcastsd (%r11), %ymm2
    vmulpd  (%r12,%rbx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%r12,%rbx), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     %r9, %r11
    add     %r8, %r12
    jmp     .Lk8
.Lk8e:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r10,%rbx)
    vmovupd %ymm1, 32(%r10,%rbx)
    add     $64, %rbx
    jmp     .L8

# ---- block of 4 columns ----
.L4:
    lea     32(%rbx), %rsi
    cmp     %r8, %rsi
    ja      .L1
    vmovupd (%r10,%rbx), %ymm0
    mov     %r14, %r11
    lea     (%r10,%r8), %r12
.Lk4:
    cmp     %r13, %r12
    jae     .Lk4e
    vbroadcastsd (%r11), %ymm2
    vmulpd  (%r12,%rbx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     %r9, %r11
    add     %r8, %r12
    jmp     .Lk4
.Lk4e:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rbx)
    add     $32, %rbx
    jmp     .L4

# ---- scalar tail ----
.L1:
    cmp     %r8, %rbx
    jae     .Lnexti
    vmovsd  (%r10,%rbx), %xmm0
    mov     %r14, %r11
    lea     (%r10,%r8), %r12
.Lk1:
    cmp     %r13, %r12
    jae     .Lk1e
    vmovsd  (%r11), %xmm2
    vmulsd  (%r12,%rbx), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     %r9, %r11
    add     %r8, %r12
    jmp     .Lk1
.Lk1e:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx)
    add     $8, %rbx
    jmp     .L1

.Lnexti:
    inc     %rax
    jmp     .Li

.Lret:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
