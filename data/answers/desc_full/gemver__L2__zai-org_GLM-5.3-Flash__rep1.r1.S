# gemver - x86-64 System V, GNU assembler, AT&T syntax.
# AVX/AVX2 (no AVX-512, no external calls).
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Register mapping on entry (System V):
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: w, x, y, z

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    /* Save scalar arguments. */
    vmovsd %xmm0, -72(%rbp)          /* alpha */
    vmovsd %xmm1, -64(%rbp)          /* beta  */

    mov    %rdi, %rbx                /* n  */
    mov    %rsi, %r12                /* A  (n x n row-major, updated in place) */
    mov    16(%rbp), %r14            /* w  (updated in place) */
    mov    24(%rbp), %r13            /* x  (updated in place) */
    /* %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2 (read-only) */

    /* Local buffer of n doubles for the x-accumulator (A^T * y). */
    mov    %rbx, %rax
    shl    $3, %rax
    add    $63, %rax
    and    $-32, %rax
    sub    %rax, %rsp
    mov    %rsp, %r15                /* acc buffer, n doubles */

/* ------------------------------------------------------------------ */
/* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                       */
/* ------------------------------------------------------------------ */
    xor    %r10d, %r10d              /* i = 0 */
.Ls1_i:
    cmp    %rbx, %r10
    jge    .Ls1_done
    mov    %r10, %rax
    imul   %rbx, %rax
    lea    (%r12,%rax,8), %rsi       /* row i of A */
    vbroadcastsd (%rdx,%r10,8), %ymm0     /* broadcast of u1[i] */
    vbroadcastsd (%r8,%r10,8), %ymm1      /* broadcast of u2[i] */
    mov    %rbx, %rdi
    and    $-4, %rdi                 /* n & ~3 */
    xor    %r11d, %r11d              /* j = 0 */
.Ls1_v:
    cmp    %rdi, %r11
    jae    .Ls1_tail
    vmovupd (%rcx,%r11,8), %ymm2     /* v1[j..j+3] */
    vmulpd  %ymm2, %ymm0, %ymm2      /* u1[i]*v1[j..] */
    vmovupd (%r9,%r11,8), %ymm3      /* v2[j..j+3] */
    vmulpd  %ymm3, %ymm1, %ymm3      /* u2[i]*v2[j..] */
    vmovupd (%rsi,%r11,8), %ymm4     /* A[i][j..j+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%r11,8)
    add    $4, %r11
    jmp    .Ls1_v
.Ls1_tail:
    cmp    %rbx, %r11
    jae    .Ls1_next
    vmovsd (%rcx,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2       /* u1[i]*v1[j] */
    vmovsd (%r9,%r11,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3       /* u2[i]*v2[j] */
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd (%rsi,%r11,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%r11,8)
    inc    %r11
    jmp    .Ls1_tail
.Ls1_next:
    inc    %r10
    jmp    .Ls1_i
.Ls1_done:

/* ------------------------------------------------------------------ */
/* Phase 2: acc = A^T * y  (accumulate into buffer, then x uses it)    */
/* ------------------------------------------------------------------ */
    /* acc[0..n-1] = 0 */
    vxorpd %xmm0, %xmm0, %xmm0
    xor    %r11d, %r11d
    mov    %rbx, %rdx
    and    $-4, %rdx                 /* n & ~3, reused by later loops */
.Lz_v:
    cmp    %rdx, %r11
    jae    .Lz_tail
    vmovups %ymm0, (%r15,%r11,8)
    add    $4, %r11
    jmp    .Lz_v
.Lz_tail:
    cmp    %rbx, %r11
    jae    .Lacc_start
    vmovsd %xmm0, (%r15,%r11,8)
    inc    %r11
    jmp    .Lz_tail

.Lacc_start:
    mov    32(%rbp), %rsi            /* y */
    xor    %r10d, %r10d              /* j = 0 */
.Lacc_j:
    cmp    %rbx, %r10
    jge    .Lacc_done
    vbroadcastsd (%rsi,%r10,8), %ymm0     /* broadcast of y[j] */
    mov    %r10, %rax
    imul   %rbx, %rax
    lea    (%r12,%rax,8), %rdi       /* row j of A */
    xor    %r11d, %r11d              /* i = 0 */
.Lacc_v:
    cmp    %rdx, %r11
    jae    .Lacc_tail
    vmovupd (%rdi,%r11,8), %ymm1     /* A[j][i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1      /* y[j]*A[j][i..] */
    vmovupd (%r15,%r11,8), %ymm2     /* acc[i..i+3] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r11,8)
    add    $4, %r11
    jmp    .Lacc_v
.Lacc_tail:
    cmp    %rbx, %r11
    jae    .Lacc_next
    vmovsd (%rdi,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r15,%r11,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%r11,8)
    inc    %r11
    jmp    .Lacc_tail
.Lacc_next:
    inc    %r10
    jmp    .Lacc_j
.Lacc_done:

/* ------------------------------------------------------------------ */
/* Phase 2b: x = x + beta*acc + z                                      */
/* ------------------------------------------------------------------ */
    vmovsd -64(%rbp), %xmm6          /* beta (scalar, for tail) */
    vbroadcastsd -64(%rbp), %ymm1    /* beta broadcast (vector) */
    mov    40(%rbp), %rdi            /* z */
    xor    %r11d, %r11d
.Lx_v:
    cmp    %rdx, %r11
    jae    .Lx_tail
    vmovupd (%r15,%r11,8), %ymm2     /* acc[i..i+3] */
    vmulpd  %ymm1, %ymm2, %ymm2      /* beta*acc */
    vmovupd (%r13,%r11,8), %ymm3     /* x[i..i+3] */
    vmovupd (%rdi,%r11,8), %ymm0     /* z[i..i+3] */
    vaddpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r11,8)
    add    $4, %r11
    jmp    .Lx_v
.Lx_tail:
    cmp    %rbx, %r11
    jae    .Lx_done
    vmovsd (%r15,%r11,8), %xmm2      /* acc[i] */
    vmulsd %xmm6, %xmm2, %xmm2       /* beta*acc[i] */
    vmovsd (%r13,%r11,8), %xmm4      /* x[i] */
    vmovsd (%rdi,%r11,8), %xmm1      /* z[i] */
    vaddsd %xmm1, %xmm4, %xmm4
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%r11,8)
    inc    %r11
    jmp    .Lx_tail
.Lx_done:

/* ------------------------------------------------------------------ */
/* Phase 3: w[i] += alpha * (A[i,:] . x)   (uses updated A and x)      */
/* ------------------------------------------------------------------ */
    vmovsd -72(%rbp), %xmm3          /* alpha */
    xor    %r10d, %r10d              /* i = 0 */
.Lw_i:
    cmp    %rbx, %r10
    jge    .Lw_done
    mov    %r10, %rax
    imul   %rbx, %rax
    lea    (%r12,%rax,8), %rsi       /* row i of A */
    vxorpd %ymm0, %ymm0, %ymm0       /* vector dot accumulator (4 lanes) */
    vxorpd %xmm5, %xmm5, %xmm5       /* scalar tail accumulator */
    xor    %r11d, %r11d              /* j = 0 */
.Lw_v:
    cmp    %rdx, %r11
    jae    .Lw_tail
    vmovupd (%rsi,%r11,8), %ymm1     /* A[i][j..j+3] */
    vmovupd (%r13,%r11,8), %ymm2     /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $4, %r11
    jmp    .Lw_v
.Lw_tail:
    /* Scalar tail: accumulate in %xmm5 (NEVER in %ymm0, whose upper   */
    /* 128 bits would be zeroed by any VEX.128 scalar instruction).   */
    cmp    %rbx, %r11
    jae    .Lw_red
    vmovsd (%rsi,%r11,8), %xmm1
    vmovsd (%r13,%r11,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1       /* A[i][j]*x[j] */
    vaddsd %xmm1, %xmm5, %xmm5       /* scalar tail sum (own register) */
    inc    %r11
    jmp    .Lw_tail
.Lw_red:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      /* lanes: (s0+s2, s1+s3) */
    vhaddpd %xmm0, %xmm0, %xmm0      /* lane 0 = full horizontal sum */
    vaddsd  %xmm5, %xmm0, %xmm0      /* add scalar-tail contribution */
    vmulsd  %xmm3, %xmm0, %xmm0      /* alpha * dot */
    vaddsd  (%r14,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)
    inc    %r10
    jmp    .Lw_i
.Lw_done:

    vzeroupper
    lea    -40(%rbp), %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
.size gemver, .-gemver
