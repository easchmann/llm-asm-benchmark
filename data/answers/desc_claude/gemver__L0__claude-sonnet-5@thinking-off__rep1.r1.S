# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z  (at 8(%rsp), 16(%rsp), 24(%rsp), 32(%rsp) at entry)

    .text
    .globl gemver
    .type gemver,@function
gemver:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r11      # padding, keeps stack 16B aligned (7 pushes total incl. return addr parity)

    # After 7 pushes (56 bytes) since entry, original stack args are now at:
    #   w = 56+8(%rsp) = 64(%rsp)
    #   x = 72(%rsp)
    #   y = 80(%rsp)
    #   z = 88(%rsp)
    movq    64(%rsp), %r10     # w
    movq    72(%rsp), %r11     # x
    movq    80(%rsp), %r12     # y
    movq    88(%rsp), %r13     # z

    sub     $80, %rsp
    movq    %rdi, 0(%rsp)      # n
    movq    %rsi, 8(%rsp)      # A
    movq    %rdx, 16(%rsp)     # u1
    movq    %rcx, 24(%rsp)     # v1
    movq    %r8,  32(%rsp)     # u2
    movq    %r9,  40(%rsp)     # v2
    movq    %r10, 48(%rsp)     # w
    movq    %r11, 56(%rsp)     # x
    movsd   %xmm0, 64(%rsp)    # alpha
    movsd   %xmm1, 72(%rsp)    # beta
    # y -> r12, z -> r13 already set.

    movq    0(%rsp), %rbx      # n
    testq   %rbx, %rbx
    jle     .Ldone_all

    # -------- Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] --------
    movq    8(%rsp), %r14      # A
    movq    16(%rsp), %r15     # u1
    xor     %rax, %rax         # i = 0
.Lstep1_i:
    cmp     %rbx, %rax
    jge     .Lstep1_done
    movsd   (%r15,%rax,8), %xmm2      # u1[i]
    movq    32(%rsp), %rcx            # u2
    movsd   (%rcx,%rax,8), %xmm3      # u2[i]
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    leaq    (%r14,%rdx,8), %r8        # A row i
    movq    24(%rsp), %r9             # v1
    movq    40(%rsp), %r10            # v2
    xor     %rcx, %rcx                # j = 0

    movq    %rbx, %r11
    andq    $-4, %r11                 # n rounded down to multiple of 4
    vbroadcastsd %xmm2, %ymm4         # u1[i] broadcast
    vbroadcastsd %xmm3, %ymm5         # u2[i] broadcast
.Lstep1_j_vec:
    cmp     %r11, %rcx
    jge     .Lstep1_j_tail
    vmovupd (%r9,%rcx,8), %ymm6       # v1[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm7      # v2[j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6
    vmovupd (%r8,%rcx,8), %ymm8
    vaddpd  %ymm8, %ymm6, %ymm8
    vmovupd %ymm8, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Lstep1_j_vec
.Lstep1_j_tail:
    cmp     %rbx, %rcx
    jge     .Lstep1_j_done
    movsd   (%r9,%rcx,8), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   (%r10,%rcx,8), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   (%r8,%rcx,8), %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lstep1_j_tail
.Lstep1_j_done:
    incq    %rax
    jmp     .Lstep1_i
.Lstep1_done:

    vzeroupper

    # -------- Step 2: x[i] += beta * sum_j A[j*n+i] * y[j] --------
    movq    8(%rsp), %r14      # A
    movq    56(%rsp), %r15     # x
    movsd   72(%rsp), %xmm1    # beta
    xor     %rax, %rax         # j = 0
.Lstep2_j:
    cmp     %rbx, %rax
    jge     .Lstep2_done
    movsd   (%r12,%rax,8), %xmm2      # y[j]
    mulsd   %xmm1, %xmm2              # beta*y[j]
    vbroadcastsd %xmm2, %ymm3
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    leaq    (%r14,%rdx,8), %r8        # A row j

    xor     %rcx, %rcx
    movq    %rbx, %r9
    andq    $-4, %r9
.Lstep2_i_vec:
    cmp     %r9, %rcx
    jge     .Lstep2_i_tail
    vmovupd (%r8,%rcx,8), %ymm4       # A[j*n + i..i+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r15,%rcx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r15,%rcx,8)
    addq    $4, %rcx
    jmp     .Lstep2_i_vec
.Lstep2_i_tail:
    cmp     %rbx, %rcx
    jge     .Lstep2_i_done
    movsd   (%r8,%rcx,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r15,%rcx,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r15,%rcx,8)
    incq    %rcx
    jmp     .Lstep2_i_tail
.Lstep2_i_done:
    incq    %rax
    jmp     .Lstep2_j
.Lstep2_done:

    vzeroupper

    # -------- Step 3: x[i] += z[i] --------
    movq    56(%rsp), %r15     # x
    xor     %rax, %rax
    movq    %rbx, %r9
    andq    $-4, %r9
.Lstep3_vec:
    cmp     %r9, %rax
    jge     .Lstep3_tail
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lstep3_vec
.Lstep3_tail:
    cmp     %rbx, %rax
    jge     .Lstep3_done
    movsd   (%r15,%rax,8), %xmm0
    movsd   (%r13,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lstep3_tail
.Lstep3_done:

    vzeroupper

    # -------- Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j] --------
    movq    8(%rsp), %r14      # A
    movq    48(%rsp), %r15     # w
    movq    56(%rsp), %rsi     # x (reuse rsi)
    movsd   64(%rsp), %xmm1    # alpha
    xor     %rax, %rax         # i = 0
.Lstep4_i:
    cmp     %rbx, %rax
    jge     .Lstep4_done
    movq    %rax, %rdx
    imulq   %rbx, %rdx
    leaq    (%r14,%rdx,8), %r8        # A row i

    vxorpd  %ymm2, %ymm2, %ymm2       # accumulator vector
    xor     %rcx, %rcx
    movq    %rbx, %r9
    andq    $-4, %r9
.Lstep4_j_vec:
    cmp     %r9, %rcx
    jge     .Lstep4_j_vec_done
    vmovupd (%r8,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm2
    addq    $4, %rcx
    jmp     .Lstep4_j_vec
.Lstep4_j_vec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Lstep4_j_tail:
    cmp     %rbx, %rcx
    jge     .Lstep4_j_tail_done
    movsd   (%r8,%rcx,8), %xmm3
    movsd   (%rsi,%rcx,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rcx
    jmp     .Lstep4_j_tail
.Lstep4_j_tail_done:
    mulsd   %xmm1, %xmm2              # alpha * sum
    movsd   (%r15,%rax,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r15,%rax,8)
    incq    %rax
    jmp     .Lstep4_i
.Lstep4_done:

    vzeroupper

.Ldone_all:
    add     $80, %rsp
    pop     %r11
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemver, .-gemver
