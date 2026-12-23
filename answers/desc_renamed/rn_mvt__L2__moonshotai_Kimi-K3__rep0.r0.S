    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function

# void cross_accumulate(const double *b, double *v, long n,
#                       const double *K, double *u, const double *c)
#   rdi = b
#   rsi = v
#   rdx = n
#   rcx = K  (column-major: element (i,j) at K[j*n + i])
#   r8  = u
#   r9  = c
#
# Computes: u += K*b  and  v += K^T*c, in one pass over K.
# For each column j:
#     u[i]   += K[j*n+i] * b[j]        (vectorizable over i, contiguous)
#     v[j]   += sum_i K[j*n+i] * c[i]  (dot product, contiguous)

cross_accumulate:
    pushq   %rbx
    movq    %rdx, %rbx
    andq    $-4, %rbx                  # n4 = n rounded down to a multiple of 4
    xorl    %r10d, %r10d               # j = 0
    movq    %rcx, %r11                 # r11 = &K[j*n] (current column base)
    testq   %rdx, %rdx
    jle     .Ldone

.Lcolumn:
    vbroadcastsd (%rdi,%r10,8), %ymm3  # ymm3 = b[j] in all 4 lanes
    vxorpd  %ymm0, %ymm0, %ymm0        # ymm0 = vector accumulator for dot product
    xorl    %eax, %eax                 # i = 0
    cmpq    %rbx, %rax
    jae     .Lreduce

.Lvector_loop:                         # process 4 rows of the column at a time
    vmovupd (%r11,%rax,8), %ymm1       # K[j*n + i .. i+3]
    vmulpd  %ymm1, %ymm3, %ymm2        # col * b[j]
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)        # u[i..i+3] += col * b[j]
    vmulpd  (%r9,%rax,8), %ymm1, %ymm1 # col * c[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate dot(col, c)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvector_loop

.Lreduce:                              # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rdx, %rax                 # scalar tail for i = n4 .. n-1
    jae     .Lstore_v
.Lscalar_tail:
    vmovsd  (%r11,%rax,8), %xmm1       # K[j*n + i]
    vmulsd  %xmm3, %xmm1, %xmm2        # col * b[j]
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)        # u[i] += col * b[j]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0        # accumulate dot(col, c)
    addq    $1, %rax
    cmpq    %rdx, %rax
    jb      .Lscalar_tail

.Lstore_v:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)       # v[j] += dot(K[:,j], c)
    addq    $1, %r10
    leaq    (%r11,%rdx,8), %r11        # advance to next column of K
    cmpq    %rdx, %r10
    jb      .Lcolumn

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   cross_accumulate, .-cross_accumulate

    .section .note.GNU-stack,"",@progbits
