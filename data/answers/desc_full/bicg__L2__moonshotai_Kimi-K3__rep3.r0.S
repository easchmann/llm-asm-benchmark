    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   rdi = m
#   rsi = n
#   rdx = A   (n x m, row-major)
#   rcx = s   (length m, output)
#   r8  = q   (length n, output)
#   r9  = p   (length m)
#   8(%rsp) = r (length n)
#
# Computes:  s = A^T r   and   q = A p
#
# Single pass over A: for each row i, the row chunk is used both to
# accumulate q[i] = dot(row, p) and to update s[j] += A[i*m+j] * r[i].

bicg:
    mov     8(%rsp), %r10           # r10 = r (7th argument)
    push    %rbx

    mov     %rdi, %rbx
    and     $-4, %rbx               # rbx = m rounded down to a multiple of 4

    # s[0..m-1] = 0
    xor     %eax, %eax
.Lzero_s:
    cmp     %rdi, %rax
    jge     .Lzero_s_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lzero_s
.Lzero_s_done:

    xor     %r11d, %r11d            # i = 0
.Louter:
    cmp     %rsi, %r11
    jge     .Ldone

    vbroadcastsd (%r10,%r11,8), %ymm2   # ymm2 = r[i] in all lanes
    vxorpd  %ymm0, %ymm0, %ymm0         # ymm0 = q[i] accumulator (4 lanes)
    xor     %eax, %eax                  # j = 0

    # Vectorized part: 4 columns per iteration
.Lvec4:
    cmp     %rbx, %rax
    jge     .Ltail_prep
    vmovupd (%rdx,%rax,8), %ymm1        # A[i][j .. j+3]
    vmulpd  (%r9,%rax,8), %ymm1, %ymm3  # A * p
    vaddpd  %ymm3, %ymm0, %ymm0         # q accumulator
    vmovupd (%rcx,%rax,8), %ymm4        # s[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1         # A * r[i]
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)        # s += A * r[i]
    add     $4, %rax
    jmp     .Lvec4

.Ltail_prep:
    # Horizontal sum of ymm0 into xmm0 (low lane)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Scalar remainder columns
.Ltail:
    cmp     %rdi, %rax
    jge     .Ltail_done
    vmovsd  (%rdx,%rax,8), %xmm1        # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0         # q[i] += A[i][j] * p[j]
    vmulsd  %xmm2, %xmm1, %xmm1         # A[i][j] * r[i]
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)        # s[j] += A[i][j] * r[i]
    inc     %rax
    jmp     .Ltail

.Ltail_done:
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i] = dot(row i, p)
    lea     (%rdx,%rdi,8), %rdx         # advance to next row of A
    inc     %r11
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
