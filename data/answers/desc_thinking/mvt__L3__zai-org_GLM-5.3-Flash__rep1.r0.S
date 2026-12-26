# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A);
#
# x1[i] += sum_j A[i*n + j]   * y_1[j]      (row-wise, vectorizable)
# x2[i] += sum_j A[j*n + i]   * y_2[j]      (done as axpy over rows of A)
#
# System V registers:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              # r14 = n
    mov     %r14, %r13
    shl     $3, %r13                # r13 = 8*n (bytes per row of A)
    mov     %r14, %r15
    and     $-4, %r15               # r15 = n & ~3 (vector body count)

# ------------------------------------------------------------------
# Part 1: x1[i] += A[i,:] . y_1    (dot products over contiguous rows)
# ------------------------------------------------------------------
    xor     %r10d, %r10d            # i = 0
    mov     %r9, %r11               # r11 = A + i*n (row pointer)
.L1_i:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xor     %eax, %eax              # j = 0
.L1_v:
    vmovupd (%r11,%rax,8), %ymm1    # A[i*n + j .. j+3]
    vmovupd (%rcx,%rax,8), %ymm2    # y_1[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r15, %rax
    jb      .L1_v

    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator for remainder
    mov     %r15, %rax
.L1_t:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rax
    cmp     %r14, %rax
    jb      .L1_t

    # horizontal sum of the 4-lane accumulator + scalar remainder
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # total in low lane
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)    # x1[i] += dot

    add     %r13, %r11
    inc     %r10
    cmp     %r14, %r10
    jb      .L1_i

# ------------------------------------------------------------------
# Part 2: x2[i] += A[j*n + i] * y_2[j]
#   For each j, scale row j of A by y_2[j] and add into x2.
#   This gives fully vectorized access to A despite the transpose.
# ------------------------------------------------------------------
    xor     %ebx, %ebx              # j = 0
    mov     %r9, %rbp               # rbp = A + j*n (row pointer)
.L2_j:
    vbroadcastsd (%r8,%rbx,8), %ymm0 # y_2[j] in all lanes
    xor     %eax, %eax              # i = 0
.L2_v:
    vmovupd (%rdx,%rax,8), %ymm1    # x2[i .. i+3]
    vmovupd (%rbp,%rax,8), %ymm2    # A[j*n + i .. i+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .L2_v

    mov     %r15, %rax
.L2_t:
    vmovsd  (%rbp,%rax,8), %xmm1
    vmulsd  (%r8,%rbx,8), %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)    # x2[i] += A[j*n+i]*y_2[j]
    inc     %rax
    cmp     %r14, %rax
    jb      .L2_t

    add     %r13, %rbp
    inc     %rbx
    cmp     %r14, %rbx
    jb      .L2_j

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mvt, .-mvt
