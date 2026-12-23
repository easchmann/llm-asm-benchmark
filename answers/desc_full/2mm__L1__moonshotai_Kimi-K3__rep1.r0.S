    .text
    .globl  mm2
    .type   mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C, double *D)
#
# SysV ABI:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B = 8(%rsp), C = 16(%rsp), D = 24(%rsp) at entry

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # after 5 pushes: B = 48(%rsp), C = 56(%rsp), D = 64(%rsp)

    vbroadcastsd %xmm0, %ymm6       # ymm6 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm7       # ymm7 = beta  in all lanes

    #------------------------------------------------------------
    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    #------------------------------------------------------------
    xorq    %r10, %r10              # i = 0
.Lp1_i:
    cmpq    %rdi, %r10
    jge     .Lp1_done

    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r12      # r12 = &A[i][0]

    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r15      # r15 = &tmp[i][0]

    movq    %rsi, %r14
    shlq    $3, %r14                # r14 = row stride of B (bytes)

    xorq    %r11, %r11              # j = 0
.Lp1_jv:
    leaq    4(%r11), %rax
    cmpq    %rsi, %rax
    jg      .Lp1_js                 # fewer than 4 columns left -> scalar

    movq    48(%rsp), %r13
    leaq    (%r13,%r11,8), %r13     # r13 = &B[0][j]

    vxorpd  %ymm2, %ymm2, %ymm2     # acc = 0
    xorq    %rbx, %rbx              # k = 0
.Lp1_kv:
    vbroadcastsd (%r12,%rbx,8), %ymm3   # A[i][k] in all lanes
    vmovupd (%r13), %ymm4               # B[k][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    %r14, %r13                  # advance to next B row
    incq    %rbx
    cmpq    %rdx, %rbx
    jl      .Lp1_kv

    vmulpd  %ymm6, %ymm2, %ymm2         # alpha * acc
    vmovupd %ymm2, (%r15,%r11,8)        # tmp[i][j..j+3]
    addq    $4, %r11
    jmp     .Lp1_jv

.Lp1_js:                                # scalar tail loop over j
    cmpq    %rsi, %r11
    jge     .Lp1_next_i
    movq    48(%rsp), %r13
    leaq    (%r13,%r11,8), %r13         # r13 = &B[0][j]
    xorpd   %xmm2, %xmm2                # sum = 0
    xorq    %rbx, %rbx                  # k = 0
.Lp1_k:
    movsd   (%r12,%rbx,8), %xmm3        # A[i][k]
    movsd   (%r13), %xmm4               # B[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    %r14, %r13
    incq    %rbx
    cmpq    %rdx, %rbx
    jl      .Lp1_k
    mulsd   %xmm0, %xmm2                # alpha * sum
    movsd   %xmm2, (%r15,%r11,8)        # tmp[i][j]
    incq    %r11
    jmp     .Lp1_js

.Lp1_next_i:
    incq    %r10
    jmp     .Lp1_i
.Lp1_done:

    #------------------------------------------------------------
    # Part 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    #   k runs over nj (rsi); C has nl (rcx) columns
    #------------------------------------------------------------
    xorq    %r10, %r10                  # i = 0
.Lp2_i:
    cmpq    %rdi, %r10
    jge     .Lp2_done

    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r12          # r12 = &tmp[i][0]

    movq    64(%rsp), %r15              # D base
    movq    %r10, %rax
    imulq   %rcx, %rax
    leaq    (%r15,%rax,8), %r15         # r15 = &D[i][0]

    movq    %rcx, %r14
    shlq    $3, %r14                    # r14 = row stride of C (bytes)

    xorq    %r11, %r11                  # j = 0
.Lp2_jv:
    leaq    4(%r11), %rax
    cmpq    %rcx, %rax
    jg      .Lp2_js                     # fewer than 4 columns left -> scalar

    movq    56(%rsp), %r13
    leaq    (%r13,%r11,8), %r13         # r13 = &C[0][j]

    vxorpd  %ymm2, %ymm2, %ymm2         # acc = 0
    xorq    %rbx, %rbx                  # k = 0
.Lp2_kv:
    vbroadcastsd (%r12,%rbx,8), %ymm3   # tmp[i][k] in all lanes
    vmovupd (%r13), %ymm4               # C[k][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    %r14, %r13                  # advance to next C row
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lp2_kv

    vmovupd (%r15,%r11,8), %ymm4        # D[i][j..j+3]
    vmulpd  %ymm7, %ymm4, %ymm4         # beta * D
    vaddpd  %ymm2, %ymm4, %ymm4         # beta*D + sum
    vmovupd %ymm4, (%r15,%r11,8)
    addq    $4, %r11
    jmp     .Lp2_jv

.Lp2_js:                                # scalar tail loop over j
    cmpq    %rcx, %r11
    jge     .Lp2_next_i
    movq    56(%rsp), %r13
    leaq    (%r13,%r11,8), %r13         # r13 = &C[0][j]
    xorpd   %xmm2, %xmm2                # sum = 0
    xorq    %rbx, %rbx                  # k = 0
.Lp2_k:
    movsd   (%r12,%rbx,8), %xmm3        # tmp[i][k]
    movsd   (%r13), %xmm4               # C[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    %r14, %r13
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lp2_k
    movsd   (%r15,%r11,8), %xmm4        # D[i][j]
    mulsd   %xmm1, %xmm4                # beta * D
    addsd   %xmm2, %xmm4                # beta*D + sum
    movsd   %xmm4, (%r15,%r11,8)
    incq    %r11
    jmp     .Lp2_js

.Lp2_next_i:
    incq    %r10
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
