# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Fixed registers for the whole function body:
#   rbx = A,  r14 = n
#   r10 = w,  r11 = x,  r12 = y,  r13 = z
#   rbp = pointer to scratch frame: [0]=alpha [8]=beta [16]=u1 [24]=v1 [32]=u2 [40]=v2
# Scratch registers usable freely inside each loop: rax, rcx, rdx, rdi, rsi, r8, r9, r15

    .text
    .globl gemver
    .type gemver,@function

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp
    movq    %rsp, %rbp

    # 6 pushes = 48 bytes, + sub 48 = 96 bytes offset to return address.
    movq    96+8(%rsp), %r10     # w
    movq    96+16(%rsp), %r11    # x
    movq    96+24(%rsp), %r12    # y
    movq    96+32(%rsp), %r13    # z

    movq    %rdi, %r14           # n
    movq    %rsi, %rbx           # A

    movsd   %xmm0, 0(%rbp)       # alpha
    movsd   %xmm1, 8(%rbp)       # beta
    movq    %rdx, 16(%rbp)       # u1
    movq    %rcx, 24(%rbp)       # v1
    movq    %r8,  32(%rbp)       # u2
    movq    %r9,  40(%rbp)       # v2

    testq   %r14, %r14
    jle     .Lepilogue

    # ================================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ================================================================
    movq    16(%rbp), %r15       # u1
    movq    32(%rbp), %r9        # u2

    xorq    %rsi, %rsi           # i = 0
.Lstep1_i:
    cmpq    %r14, %rsi
    jge     .Lstep2_entry

    movsd   (%r15,%rsi,8), %xmm2    # a = u1[i]
    movsd   (%r9,%rsi,8), %xmm3     # b = u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi      # &A[i*n]

    movq    24(%rbp), %r8            # v1
    movq    40(%rbp), %rcx           # v2

    xorq    %rdx, %rdx
    movq    %r14, %rax
    andq    $-4, %rax                # n4 = n rounded down to multiple of 4

.Lstep1_j_vec:
    cmpq    %rax, %rdx
    jge     .Lstep1_j_tail

    vmovupd (%r8,%rdx,8), %ymm4      # v1[j..j+3]
    vmovupd (%rcx,%rdx,8), %ymm5     # v2[j..j+3]
    vmovupd (%rdi,%rdx,8), %ymm6     # A chunk

    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6

    vmovupd %ymm6, (%rdi,%rdx,8)

    addq    $4, %rdx
    jmp     .Lstep1_j_vec

.Lstep1_j_tail:
    cmpq    %r14, %rdx
    jge     .Lstep1_i_next

    movsd   (%r8,%rdx,8), %xmm4
    movsd   (%rcx,%rdx,8), %xmm5
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   (%rdi,%rdx,8), %xmm4
    movsd   %xmm4, (%rdi,%rdx,8)

    incq    %rdx
    jmp     .Lstep1_j_tail

.Lstep1_i_next:
    incq    %rsi
    jmp     .Lstep1_i

    # ================================================================
    # Step 2: x = x + beta * A^T * y + z
    #   t[j] = sum_i A[i*n+j] * y[i]   (computed into a temp buffer)
    #   x[j] = x[j] + beta*t[j] + z[j]
    # ================================================================
.Lstep2_entry:
    movq    %r14, %rax
    shlq    $3, %rax                  # n*8
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp                # allocate temp buffer (rbp still points to
                                       # the fixed scratch frame above this buffer)
    movq    %rsp, %r9                 # r9 = t[] base

    # zero t[]
    xorq    %rdx, %rdx
    movq    %r14, %rax
    andq    $-4, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lstep2_zero_vec:
    cmpq    %rax, %rdx
    jge     .Lstep2_zero_tail
    vmovupd %ymm0, (%r9,%rdx,8)
    addq    $4, %rdx
    jmp     .Lstep2_zero_vec
.Lstep2_zero_tail:
    cmpq    %r14, %rdx
    jge     .Lstep2_rows
    movsd   %xmm0, (%r9,%rdx,8)
    incq    %rdx
    jmp     .Lstep2_zero_tail

.Lstep2_rows:
    xorq    %rsi, %rsi                # i = 0
.Lstep2_i:
    cmpq    %r14, %rsi
    jge     .Lstep3_entry

    movsd   (%r12,%rsi,8), %xmm2      # y[i]
    vbroadcastsd %xmm2, %ymm2

    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi        # &A[i*n]

    xorq    %rdx, %rdx
    movq    %r14, %rax
    andq    $-4, %rax
.Lstep2_j_vec:
    cmpq    %rax, %rdx
    jge     .Lstep2_j_tail

    vmovupd (%rdi,%rdx,8), %ymm3
    vmovupd (%r9,%rdx,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rdx,8)

    addq    $4, %rdx
    jmp     .Lstep2_j_vec

.Lstep2_j_tail:
    cmpq    %r14, %rdx
    jge     .Lstep2_i_next

    movsd   (%rdi,%rdx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r9,%rdx,8), %xmm3
    movsd   %xmm3, (%r9,%rdx,8)

    incq    %rdx
    jmp     .Lstep2_j_tail

.Lstep2_i_next:
    incq    %rsi
    jmp     .Lstep2_i

    # ================================================================
    # Step 3: x[j] = x[j] + beta*t[j] + z[j]
    # ================================================================
.Lstep3_entry:
    vbroadcastsd 8(%rbp), %ymm1        # beta (frame pointer rbp still valid)

    xorq    %rdx, %rdx
    movq    %r14, %rax
    andq    $-4, %rax
.Lstep3_vec:
    cmpq    %rax, %rdx
    jge     .Lstep3_tail

    vmovupd (%r9,%rdx,8), %ymm2        # t[j..]
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r11,%rdx,8), %ymm3       # x[j..]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r13,%rdx,8), %ymm4       # z[j..]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rdx,8)

    addq    $4, %rdx
    jmp     .Lstep3_vec

.Lstep3_tail:
    cmpq    %r14, %rdx
    jge     .Lstep4_entry

    movsd   (%r9,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r11,%rdx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   (%r13,%rdx,8), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r11,%rdx,8)

    incq    %rdx
    jmp     .Lstep3_tail

    # ================================================================
    # Step 4: w = w + alpha * A * x
    # (temp buffer t[] no longer needed; it's deallocated at the end)
    # ================================================================
.Lstep4_entry:
    movsd   0(%rbp), %xmm0             # alpha (scalar form, reused per-row)

    xorq    %rsi, %rsi                 # i = 0
.Lstep4_i:
    cmpq    %r14, %rsi
    jge     .Lepilogue_dealloc

    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rdi         # &A[i*n]

    vxorpd  %ymm2, %ymm2, %ymm2         # partial sums
    xorq    %rdx, %rdx
    movq    %r14, %rax
    andq    $-4, %rax
.Lstep4_j_vec:
    cmpq    %rax, %rdx
    jge     .Lstep4_j_reduce

    vmovupd (%rdi,%rdx,8), %ymm3
    vmovupd (%r11,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rdx
    jmp     .Lstep4_j_vec

.Lstep4_j_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    haddpd  %xmm2, %xmm2
.Lstep4_j_tail:
    cmpq    %r14, %rdx
    jge     .Lstep4_store

    movsd   (%rdi,%rdx,8), %xmm3
    mulsd   (%r11,%rdx,8), %xmm3
    addsd   %xmm3, %xmm2

    incq    %rdx
    jmp     .Lstep4_j_tail

.Lstep4_store:
    mulsd   %xmm0, %xmm2
    addsd   (%r10,%rsi,8), %xmm2
    movsd   %xmm2, (%r10,%rsi,8)

    incq    %rsi
    jmp     .Lstep4_i

.Lepilogue_dealloc:
    movq    %rbp, %rsp            # free temp buffer (restore to fixed frame top)

.Lepilogue:
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size gemver, .-gemver
