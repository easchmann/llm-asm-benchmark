    .text
    .p2align 4
    .globl gemver
    .type  gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64:
#   rdi = n          xmm0 = alpha       stack args (relative to entry rsp):
#   rsi = A          xmm1 = beta          +8  w    +16  x    +24  y    +32  z
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#
# Register usage:
#   rbx = n,  rbp = A,  r12 = u1,  r13 = v1,  r14 = u2,  r15 = v2
#   rsi = 8*n (byte length of one vector),  rax = 8*n - 32 (last 4-lane start)
#   r10 = x,  r9 = y,  rcx = z,  r8 = w
#   rdi = outer loop counter (bytes),  rdx = inner loop counter (bytes)
#   r11 = pointer to the current row of A
#   ymm14 = alpha broadcast,  ymm15 = beta broadcast,
#   ymm0..ymm4, xmm5 = temporaries / accumulators
#
# No FMA instructions are used; operations are plain AVX/SSE2 so that the
# per-element rounding matches the plain C loops as closely as possible.
gemver:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $72, %rsp

    mov    %rdi, %rbx                 # n
    mov    %rsi, %rbp                 # A
    mov    %rbx, %rsi
    shl    $3, %rsi                   # 8*n : full byte length of one vector
    mov    %rsi, %rax
    sub    $32, %rax                  # 8*n - 32 : last valid start of a
                                      #             4-lane chunk (may be < 0)
    mov    %rdx, %r12                 # u1
    mov    %rcx, %r13                 # v1
    mov    %r8,  %r14                 # u2
    mov    %r9,  %r15                 # v2
    vmovsd %xmm0, 32(%rsp)            # spill alpha
    vmovsd %xmm1, 40(%rsp)            # spill beta
    vbroadcastsd 32(%rsp), %ymm14     # alpha in every lane
    vbroadcastsd 40(%rsp), %ymm15     # beta  in every lane

    # ------------------------------------------------------------------
    # step 1:  A[i][j] = ((A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j])
    # ------------------------------------------------------------------
    xor    %edi, %edi                 # i*8
.Li1:
    cmp    %rsi, %rdi
    jae    .Lp2
    vbroadcastsd (%r12,%rdi,1), %ymm0 # u1[i]
    vbroadcastsd (%r14,%rdi,1), %ymm1 # u2[i]
    mov    %rdi, %r11
    imul   %rbx, %r11                 # (i*8)*n = i*n*8 bytes
    add    %rbp, %r11                 # &A[i][0]
    xor    %edx, %edx                 # j*8
.Lv1:
    cmp    %rax, %rdx
    jg     .Ls1                       # no room for a full 4-lane chunk
    vmovupd (%r13,%rdx,1), %ymm2      # v1[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm2        # u1[i]*v1[j]
    vmovupd (%r11,%rdx,1), %ymm4      # A[i][j..j+3]
    vaddpd %ymm2, %ymm4, %ymm4        # A + u1v1
    vmovupd (%r15,%rdx,1), %ymm3      # v2[j..j+3]
    vmulpd %ymm1, %ymm3, %ymm3        # u2[i]*v2[j]
    vaddpd %ymm3, %ymm4, %ymm4        # + u2v2
    vmovupd %ymm4, (%r11,%rdx,1)
    add    $32, %rdx
    jmp    .Lv1
.Ls1:
    cmp    %rsi, %rdx
    jae    .Lni1
    vmovsd (%r11,%rdx,1), %xmm2       # A[i][j]
    vmovsd (%r13,%rdx,1), %xmm3       # v1[j]
    vmulsd %xmm0, %xmm3, %xmm3        # u1[i]*v1[j]
    vaddsd %xmm3, %xmm2, %xmm2        # A + u1v1
    vmovsd (%r15,%rdx,1), %xmm3       # v2[j]
    vmulsd %xmm1, %xmm3, %xmm3        # u2[i]*v2[j]
    vaddsd %xmm3, %xmm2, %xmm2        # + u2v2
    vmovsd %xmm2, (%r11,%rdx,1)
    add    $8, %rdx
    jmp    .Ls1
.Lni1:
    add    $8, %rdi
    jmp    .Li1

    # ------------------------------------------------------------------
    # step 2:  x[i] = x[i] + beta * A[j][i] * y[j]   (j outer, i vectorized)
    #          x[i] = x[i] + z[i]                   (afterwards)
    # ------------------------------------------------------------------
.Lp2:
    mov    136(%rsp), %r10            # x
    mov    144(%rsp), %r9             # y
    mov    152(%rsp), %rcx            # z
    xor    %edi, %edi                 # j*8
.Lj2:
    cmp    %rsi, %rdi
    jae    .Lz
    mov    %rdi, %r11
    imul   %rbx, %r11                 # (j*8)*n = j*n*8 bytes
    add    %rbp, %r11                 # &A[j][0]
    vbroadcastsd (%r9,%rdi,1), %ymm0  # y[j]
    xor    %edx, %edx                 # i*8
.Lv2:
    cmp    %rax, %rdx
    jg     .Ls2
    vmovupd (%r11,%rdx,1), %ymm1      # A[j][i..i+3]
    vmulpd %ymm15, %ymm1, %ymm1       # beta * A
    vmulpd %ymm0, %ymm1, %ymm1        # * y[j]
    vaddpd (%r10,%rdx,1), %ymm1, %ymm2  # x[i..i+3] + term
    vmovupd %ymm2, (%r10,%rdx,1)
    add    $32, %rdx
    jmp    .Lv2
.Ls2:
    cmp    %rsi, %rdx
    jae    .Lnj2
    vmovsd (%r11,%rdx,1), %xmm1       # A[j][i]
    vmulsd %xmm15, %xmm1, %xmm1       # beta * A
    vmulsd %xmm0, %xmm1, %xmm1        # * y[j]
    vaddsd (%r10,%rdx,1), %xmm1, %xmm2
    vmovsd %xmm2, (%r10,%rdx,1)
    add    $8, %rdx
    jmp    .Ls2
.Lnj2:
    add    $8, %rdi
    jmp    .Lj2

.Lz:                                  # x[i] += z[i]
    xor    %edx, %edx
.Lvz:
    cmp    %rax, %rdx
    jg     .Lsz
    vmovupd (%r10,%rdx,1), %ymm0      # x[i..i+3]
    vaddpd (%rcx,%rdx,1), %ymm0, %ymm0  # + z[i..i+3]
    vmovupd %ymm0, (%r10,%rdx,1)
    add    $32, %rdx
    jmp    .Lvz
.Lsz:
    cmp    %rsi, %rdx
    jae    .Lp3
    vmovsd (%r10,%rdx,1), %xmm0
    vaddsd (%rcx,%rdx,1), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rdx,1)
    add    $8, %rdx
    jmp    .Lsz

    # ------------------------------------------------------------------
    # step 3:  w[i] += alpha * (dot(A[i][:], x[:]))   with the updated x
    # ------------------------------------------------------------------
.Lp3:
    mov    128(%rsp), %r8             # w
    xor    %edi, %edi                 # i*8
.Li3:
    cmp    %rsi, %rdi
    jae    .Ldone
    mov    %rdi, %r11
    imul   %rbx, %r11                 # (i*8)*n = i*n*8 bytes
    add    %rbp, %r11                 # &A[i][0]
    vxorpd %ymm0, %ymm0, %ymm0        # vector dot accumulator
    vxorpd %xmm5, %xmm5, %xmm5        # scalar accumulator for tail terms
    xor    %edx, %edx                 # j*8
.Lv3:
    cmp    %rax, %rdx
    jg     .Ls3
    vmovupd (%r11,%rdx,1), %ymm1      # A[i][j..j+3]
    vmulpd %ymm14, %ymm1, %ymm1       # alpha * A
    vmulpd (%r10,%rdx,1), %ymm1, %ymm1  # * x[j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0        # acc += term
    add    $32, %rdx
    jmp    .Lv3
.Ls3:
    cmp    %rsi, %rdx
    jae    .Lhsum
    vmovsd (%r11,%rdx,1), %xmm1       # A[i][j]
    vmulsd %xmm14, %xmm1, %xmm1       # alpha * A
    vmulsd (%r10,%rdx,1), %xmm1, %xmm1  # * x[j]
    vaddsd %xmm1, %xmm5, %xmm5        # scalar acc += term
    add    $8, %rdx
    jmp    .Ls3
.Lhsum:
    vextractf128 $1, %ymm0, %xmm1     # high half of dot accumulator
    vaddpd %xmm0, %xmm1, %xmm1        # pairwise adds
    vunpckhpd %xmm1, %xmm1, %xmm2     # lane1 -> lane0
    vaddsd %xmm2, %xmm1, %xmm1        # full 4-lane sum
    vaddsd %xmm5, %xmm1, %xmm1        # add tail terms
    vaddsd (%r8,%rdi,1), %xmm1, %xmm1 # + w[i]
    vmovsd %xmm1, (%r8,%rdi,1)
    add    $8, %rdi
    jmp    .Li3

.Ldone:
    add    $72, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
