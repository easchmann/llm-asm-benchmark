# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# computes s = A^T r, q = A p for an n x m row-major matrix A.
# Per row i:  q[i] = sum_j A[i][j]*p[j],  s[j] += A[i][j]*r[i].

    .text
    .globl bicg
    .type bicg, @function
bicg:
    push %rbx
    push %r12
    # stack: [rsp]=rbx, [rsp+8]=r12, [rsp+16]=ret, [rsp+24]=r (7th arg)
    mov 24(%rsp), %r12           # r pointer (advanced row by row)

    vpxor %xmm3, %xmm3, %xmm3    # s accumulator (shared across all rows)
    # r10 = (m & ~3) * 8  -> byte count handled by vector loop
    mov %rdi, %r10
    and $-4, %r10
    shl $3, %r10
    # r11 = m * 8         -> total byte count of a row
    mov %rdi, %r11
    shl $3, %r11

row_loop:                        # i = 0 .. n-1
    vbroadcastsd (%r12), %ymm5   # ymm5 = r[i] broadcast to all lanes
    add $8, %r12
    vxorpd %xmm0, %xmm0, %xmm0   # q accumulator (vector part)
    vxorpd %xmm6, %xmm6, %xmm6   # q accumulator (scalar tail part)
    xor %eax, %eax               # j byte offset

vec_loop:                        # process 4 doubles per iteration
    cmp %r10, %rax
    jae tail
    vmovupd (%rdx,%rax), %ymm1   # A[i][j .. j+3]
    vmovupd (%r9,%rax), %ymm2    # p[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm2   # A * p
    vaddpd %ymm2, %ymm0, %ymm0   # qacc += A * p
    vmulpd %ymm5, %ymm1, %ymm4   # A * r[i]
    vaddpd %ymm4, %ymm3, %ymm3   # s[j..j+3] += A * r[i]
    vmovupd %ymm3, (%rcx,%rax)
    add $32, %rax
    jmp vec_loop

tail:                            # scalar remainder (j = m & ~3 .. m-1)
    cmp %r11, %rax
    jae hsum
    vmovsd (%rdx,%rax), %xmm1    # A[i][j]
    vmovsd (%r9,%rax), %xmm2     # p[j]
    vmulsd %xmm2, %xmm1, %xmm2   # A[i][j] * p[j]
    vaddsd %xmm2, %xmm6, %xmm6   # scalar q accumulation
    vmulsd %xmm5, %xmm1, %xmm1   # A[i][j] * r[i]
    vmovsd (%rcx,%rax), %xmm3    # s[j]
    vaddsd %xmm1, %xmm3, %xmm3   # s[j] += A[i][j] * r[i]
    vmovsd %xmm3, (%rcx,%rax)
    add $8, %rax
    jmp tail

hsum:                            # reduce row dot product -> q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm6, %xmm0, %xmm0   # add scalar tail contribution
    vmovsd %xmm0, (%r8)
    add $8, %r8
    add %r11, %rdx               # advance A to next row
    dec %rsi
    jne row_loop

    vzeroupper
    pop %r12
    pop %rbx
    ret
    .size bicg, .-bicg
