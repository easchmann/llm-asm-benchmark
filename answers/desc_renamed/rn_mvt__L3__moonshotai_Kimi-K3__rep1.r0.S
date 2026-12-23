    .text
    .globl cross_accumulate
    .type cross_accumulate, @function

# void cross_accumulate(const double *b, double *v, long n,
#                       const double *K, double *u, const double *c)
#
#   u += K * b      (K is column-major: K(i,j) = K[j*n + i])
#   v += K^T * c
#
# Arguments (System V):
#   rdi = b
#   rsi = v
#   rdx = n
#   rcx = K
#   r8  = u
#   r9  = c
#
# Strategy: iterate over columns j of K (each column is contiguous).
# For each column:
#   - broadcast b[j], do u[i] += b[j] * K[j*n+i] vectorised over i
#   - accumulate dot(K[:,j], c) vectorised, reduce, add to v[j]

cross_accumulate:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r12              # r12 = n
    mov     %rcx, %r14              # r14 = pointer to current column K + j*n
    xor     %r13, %r13              # r13 = j

.Louter:
    cmp     %r12, %r13              # j >= n ?
    jge     .Ldone

    vbroadcastsd (%rdi,%r13,8), %ymm4   # ymm4 = b[j] in all lanes

    vxorpd  %ymm0, %ymm0, %ymm0     # dot-product accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar-tail accumulator

    xor     %r15, %r15              # r15 = i

    # ---- main loop: 16 doubles per iteration ----
    mov     %r12, %rbx
    and     $-16, %rbx              # rbx = n rounded down to multiple of 16
.Lloop16:
    cmp     %rbx, %r15
    jge     .Lsetup4

    vmovupd   (%r14,%r15,8), %ymm8  # K[j*n + i .. i+15]
    vmovupd 32(%r14,%r15,8), %ymm9
    vmovupd 64(%r14,%r15,8), %ymm10
    vmovupd 96(%r14,%r15,8), %ymm11

    # u[i..] += b[j] * K[j*n+i..]
    vmulpd  %ymm8, %ymm4, %ymm12
    vaddpd   (%r8,%r15,8), %ymm12, %ymm12
    vmovupd %ymm12,   (%r8,%r15,8)

    vmulpd  %ymm9, %ymm4, %ymm13
    vaddpd 32(%r8,%r15,8), %ymm13, %ymm13
    vmovupd %ymm13, 32(%r8,%r15,8)

    vmulpd  %ymm10, %ymm4, %ymm14
    vaddpd 64(%r8,%r15,8), %ymm14, %ymm14
    vmovupd %ymm14, 64(%r8,%r15,8)

    vmulpd  %ymm11, %ymm4, %ymm15
    vaddpd 96(%r8,%r15,8), %ymm15, %ymm15
    vmovupd %ymm15, 96(%r8,%r15,8)

    # accumulator += c[i..] * K[j*n+i..]
    vmulpd   (%r9,%r15,8), %ymm8, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    vmulpd 32(%r9,%r15,8), %ymm9, %ymm13
    vaddpd  %ymm13, %ymm1, %ymm1
    vmulpd 64(%r9,%r15,8), %ymm10, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd 96(%r9,%r15,8), %ymm11, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3

    add     $16, %r15
    jmp     .Lloop16

    # ---- 4 doubles per iteration ----
.Lsetup4:
    mov     %r12, %rbx
    and     $-4, %rbx               # rbx = n rounded down to multiple of 4
.Lloop4:
    cmp     %rbx, %r15
    jge     .Lscalar

    vmovupd (%r14,%r15,8), %ymm8

    vmulpd  %ymm8, %ymm4, %ymm12
    vaddpd  (%r8,%r15,8), %ymm12, %ymm12
    vmovupd %ymm12, (%r8,%r15,8)

    vmulpd  (%r9,%r15,8), %ymm8, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0

    add     $4, %r15
    jmp     .Lloop4

    # ---- scalar tail ----
.Lscalar:
    cmp     %r12, %r15
    jge     .Lhsum

    vmovsd  (%r14,%r15,8), %xmm6    # K[j*n+i]

    vmulsd  %xmm4, %xmm6, %xmm7     # b[j] * K[j*n+i]
    vaddsd  (%r8,%r15,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%r8,%r15,8)     # u[i] += ...

    vmulsd  (%r9,%r15,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5     # acc += c[i] * K[j*n+i]

    inc     %r15
    jmp     .Lscalar

    # ---- horizontal reduction of the dot product ----
.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = full sum
    vaddsd  %xmm5, %xmm0, %xmm0     # add scalar-tail sum

    vaddsd  (%rsi,%r13,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r13,8)    # v[j] += dot(K[:,j], c)

    # advance to next column
    lea     (%r14,%r12,8), %r14     # r14 += n*8
    inc     %r13
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
