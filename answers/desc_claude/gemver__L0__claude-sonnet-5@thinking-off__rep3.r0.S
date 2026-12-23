# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64:
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z

    .text
    .globl gemver
    .type gemver, @function
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Lepilogue

    # Load stack arguments (after 6 pushes, ret addr at rsp+48)
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %r12      # y
    movq    80(%rsp), %r13      # z

    # Allocate space to store alpha/beta
    sub     $32, %rsp
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta
    # recompute stack-arg offsets after sub: now ret addr at rsp+80
    movq    88(%rsp), %r10      # w
    movq    96(%rsp), %r11      # x
    movq    104(%rsp), %r12     # y
    movq    112(%rsp), %r13     # z

    movq    %rdi, %rbx          # n
    movq    %rsi, %rbp          # A
    movq    %rdx, %r14          # u1
    movq    %rcx, %r15          # v1
    # u2 (r8), v2 (r9) kept as-is

    # ---------------- Loop 1 ----------------
    # for i in [0,n): A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %rsi, %rsi                # i
.L1_i_loop:
    cmpq    %rbx, %rsi
    jge     .L1_i_done

    movsd   (%r14,%rsi,8), %xmm2      # u1[i]
    movsd   (%r8,%rsi,8), %xmm3       # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%rbp,%rax,8), %rcx       # &A[i*n]

    movq    %rbx, %rax
    andq    $-4, %rax                 # n4
    xorq    %rdx, %rdx                # j

.L1_j_vec:
    cmpq    %rax, %rdx
    jge     .L1_j_rem
    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd (%r15,%rdx,8), %ymm5
    vmovupd (%r9,%rdx,8), %ymm6
    vmulpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .L1_j_vec

.L1_j_rem:
    cmpq    %rbx, %rdx
    jge     .L1_j_done
    movsd   (%rcx,%rdx,8), %xmm4
    movsd   (%r15,%rdx,8), %xmm5
    movsd   (%r9,%rdx,8), %xmm6
    mulsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .L1_j_rem

.L1_j_done:
    incq    %rsi
    jmp     .L1_i_loop
.L1_i_done:

    # ---------------- Loop 2 ----------------
    # for i: for j: x[i] += beta * A[j*n+i] * y[j]
    movsd   8(%rsp), %xmm1             # beta (reload, in case clobbered)
    xorq    %rsi, %rsi                 # i
.L2_i_loop:
    cmpq    %rbx, %rsi
    jge     .L2_i_done

    xorq    %rdx, %rdx                 # j
    vxorpd  %xmm8, %xmm8, %xmm8        # accumulator (scalar low lane)
    movq    %rsi, %r8                  # column index i (reuse r8, u2 no longer needed this loop... but we need u2 in loop1 only, safe now)
.L2_j_loop:
    cmpq    %rbx, %rdx
    jge     .L2_j_done
    movq    %rdx, %rax
    imulq   %rbx, %rax
    addq    %rsi, %rax
    movsd   (%rbp,%rax,8), %xmm4        # A[j*n+i]
    movsd   (%r12,%rdx,8), %xmm5        # y[j]
    mulsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm8
    incq    %rdx
    jmp     .L2_j_loop
.L2_j_done:
    movsd   (%r11,%rsi,8), %xmm4
    addsd   %xmm8, %xmm4
    movsd   %xmm4, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L2_i_loop
.L2_i_done:

    # ---------------- Loop 3 ----------------
    # for i: x[i] += z[i]
    xorq    %rsi, %rsi
    movq    %rbx, %rax
    andq    $-4, %rax
.L3_vec:
    cmpq    %rax, %rsi
    jge     .L3_rem
    vmovupd (%r11,%rsi,8), %ymm0
    vmovupd (%r13,%rsi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L3_vec
.L3_rem:
    cmpq    %rbx, %rsi
    jge     .L3_done
    movsd   (%r11,%rsi,8), %xmm0
    movsd   (%r13,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L3_rem
.L3_done:

    # ---------------- Loop 4 ----------------
    # for i: for j: w[i] += alpha * A[i*n+j] * x[j]
    movsd   0(%rsp), %xmm0              # alpha (reload)
    vbroadcastsd %xmm0, %ymm9           # broadcast alpha into ymm9
    xorq    %rsi, %rsi                  # i
.L4_i_loop:
    cmpq    %rbx, %rsi
    jge     .L4_i_done

    movq    %rsi, %rax
    imulq   %rbx, %rax
    leaq    (%rbp,%rax,8), %rcx         # &A[i*n]

    vxorpd  %ymm10, %ymm10, %ymm10      # vector accumulator
    xorq    %rdx, %rdx
    movq    %rbx, %rax
    andq    $-4, %rax

.L4_j_vec:
    cmpq    %rax, %rdx
    jge     .L4_j_rem
    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd (%r11,%rdx,8), %ymm5
    vmulpd  %ymm9, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm10, %ymm10
    addq    $4, %rdx
    jmp     .L4_j_vec

.L4_j_rem:
    cmpq    %rbx, %rdx
    jge     .L4_reduce
    movsd   (%rcx,%rdx,8), %xmm4
    movsd   (%r11,%rdx,8), %xmm5
    mulsd   %xmm0, %xmm4
    mulsd   %xmm5, %xmm4
    vmovq   %xmm4, %rax
    vmovq   %rax, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10      # accumulate into low lane of ymm10
    incq    %rdx
    jmp     .L4_j_rem

.L4_reduce:
    # horizontal sum of ymm10 (4 doubles) into scalar
    vextractf128 $1, %ymm10, %xmm11
    vaddpd  %xmm11, %xmm10, %xmm10
    vhaddpd %xmm10, %xmm10, %xmm10

    movsd   (%r10,%rsi,8), %xmm4
    addsd   %xmm10, %xmm4
    movsd   %xmm4, (%r10,%rsi,8)

    incq    %rsi
    jmp     .L4_i_loop
.L4_i_done:

    add     $32, %rsp

.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
