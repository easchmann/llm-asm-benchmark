# ---------------------------------------------------------------------------
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * sum_j A[j][i]*y[j]      (loop nesting swapped so A is
#                                                 streamed row-wise; the order
#                                                 in which contributions reach
#                                                 each x[i] is unchanged)
#      x[i]    += z[i]
#   3) w[i]    += alpha * sum_j A[i][j]*x[j]     (uses already updated x)
#
# GNU as, AT&T syntax, System V AMD64.  Uses AVX/AVX2 only (no AVX-512),
# makes no calls.  Callee-saved registers used and restored: rbx, r12, r13.
# ---------------------------------------------------------------------------
    .text
    .globl gemver
    .type gemver, @function
    .p2align 4
gemver:
    push %rbx
    push %r12
    push %r13

    # Int/ptr args:  %rdi=n %rsi=A %rdx=u1 %rcx=v1 %r8=u2 %r9=v2
    # FP args:       %xmm0=alpha %xmm1=beta
    # Stack args (after 3 pushes): w=32(%rsp) x=40(%rsp) y=48(%rsp) z=56(%rsp)

    lea 0(,%rdi,8), %rbx            # %rbx = 8*n : A row stride in bytes
    lea -3(%rdi), %r12              # %r12 = n-3 : limit for 4-wide vector loops
    lea -7(%rdi), %r13              # %r13 = n-7 : limit for 8-wide loop (step 3)

    # ------------------- Step 1 : A += u1*v1^T + u2*v2^T -------------------
    mov %rsi, %rax                  # %rax = &A[i][0]
    xor %r10d, %r10d                # i = 0
    .p2align 4
.Lg1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm4   # all lanes = u1[i]
    vbroadcastsd (%r8,%r10,8),  %ymm5   # all lanes = u2[i]
    xor %r11d, %r11d                # j = 0
    .p2align 4
.Lg1_vec:
    cmp %r12, %r11
    jge .Lg1_tail
    vmulpd (%rcx,%r11,8), %ymm4, %ymm2  # u1[i]*v1[j..j+3]
    vaddpd (%rax,%r11,8), %ymm2, %ymm2  # A[i][j..] + u1[i]*v1[j..]
    vmulpd (%r9,%r11,8),  %ymm5, %ymm3  # u2[i]*v2[j..j+3]
    vaddpd %ymm3, %ymm2, %ymm2          # + u2[i]*v2[j..]   (same order as C)
    vmovupd %ymm2, (%rax,%r11,8)
    add $4, %r11
    jmp .Lg1_vec
    .p2align 4
.Lg1_tail:
    cmp %rdi, %r11
    jge .Lg1_next
    vmulsd (%rcx,%r11,8), %xmm4, %xmm2  # u1[i]*v1[j]  (lane 0 of %xmm4)
    vaddsd (%rax,%r11,8), %xmm2, %xmm2  # + A[i][j]
    vmulsd (%r9,%r11,8),  %xmm5, %xmm3  # u2[i]*v2[j]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%r11,8)
    inc %r11
    jmp .Lg1_tail
.Lg1_next:
    add %rbx, %rax                  # advance to next row of A
    inc %r10
    cmp %rdi, %r10
    jl  .Lg1_row

    # -------- Step 2 : x[i] += beta * sum_j A[j][i]*y[j] ;  x[i] += z[i] --------
    vbroadcastsd %xmm1, %ymm2       # all lanes = beta (AVX2)
    mov 40(%rsp), %rcx              # %rcx = x
    mov 48(%rsp), %rdx              # %rdx = y
    mov %rsi, %rax                  # %rax = &A[j][0]
    xor %r10d, %r10d                # j = 0 (row of A)
    .p2align 4
.Lg2_row:
    vbroadcastsd (%rdx,%r10,8), %ymm3   # all lanes = y[j]
    xor %r11d, %r11d                # i = 0 (column)
.Lg2_vec:
    cmp %r12, %r11
    jge .Lg2_tail
    vmulpd (%rax,%r11,8), %ymm2, %ymm4  # beta * A[j][i..i+3]
    vmulpd %ymm3, %ymm4, %ymm4          # * y[j]
    vaddpd (%rcx,%r11,8), %ymm4, %ymm4  # + x[i..]
    vmovupd %ymm4, (%rcx,%r11,8)
    add $4, %r11
    jmp .Lg2_vec
.Lg2_tail:
    cmp %rdi, %r11
    jge .Lg2_next
    vmulsd (%rax,%r11,8), %xmm2, %xmm4  # beta * A[j][i]
    vmulsd %xmm3, %xmm4, %xmm4          # * y[j]
    vaddsd (%rcx,%r11,8), %xmm4, %xmm4  # + x[i]
    vmovsd  %xmm4, (%rcx,%r11,8)
    inc %r11
    jmp .Lg2_tail
.Lg2_next:
    add %rbx, %rax
    inc %r10
    cmp %rdi, %r10
    jl  .Lg2_row

    # x[i] += z[i]
    mov 56(%rsp), %rdx              # %rdx = z
    xor %r11d, %r11d
.Lg2z_vec:
    cmp %r12, %r11
    jge .Lg2z_tail
    vmovupd (%rcx,%r11,8), %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r11,8)
    add $4, %r11
    jmp .Lg2z_vec
.Lg2z_tail:
    cmp %rdi, %r11
    jge .Lg3_init
    vmovsd (%rcx,%r11,8), %xmm1
    vaddsd (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rcx,%r11,8)
    inc %r11
    jmp .Lg2z_tail

    # ------------- Step 3 : w[i] += alpha * sum_j A[i][j]*x[j] -------------
.Lg3_init:
    mov 32(%rsp), %rdx              # %rdx = w
    mov %rsi, %rax                  # %rax = &A[i][0]
    xor %r10d, %r10d                # i = 0
    .p2align 4
.Lg3_row:
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator (even 4-wide chunks)
    vxorpd %ymm4, %ymm4, %ymm4      # accumulator (odd  4-wide chunks)
    vxorps %xmm3, %xmm3, %xmm3      # accumulator (scalar tail)
    xor %r11d, %r11d                # j = 0
.Lg3_vec8:
    cmp %r13, %r11                  # while (j+8 <= n): two chunks / iter
    jge .Lg3_vec4
    vmovupd (%rax,%r11,8), %ymm2
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm2 # A[i][j..]*x[j..]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd 32(%rax,%r11,8), %ymm2
    vmulpd  32(%rcx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    add $8, %r11
    jmp .Lg3_vec8
.Lg3_vec4:
    cmp %r12, %r11
    jge .Lg3_tail
    vmovupd (%rax,%r11,8), %ymm2
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add $4, %r11
    jmp .Lg3_vec4
.Lg3_tail:
    cmp %rdi, %r11
    jge .Lg3_red
    vmovsd (%rax,%r11,8), %xmm2
    vmulsd (%rcx,%r11,8), %xmm2, %xmm2  # A[i][j]*x[j]
    vaddsd %xmm2, %xmm3, %xmm3
    inc %r11
    jmp .Lg3_tail
.Lg3_red:
    vaddpd  %ymm4, %ymm1, %ymm1         # merge the two vector accumulators
    vextractf128 $1, %ymm1, %xmm2       # %xmm2 = lanes 2,3
    vaddpd  %xmm1, %xmm2, %xmm2         # (l2,l3) + (l0,l1)
    vhaddpd %xmm2, %xmm2, %xmm2         # lane 0 = full dot product
    vaddsd  %xmm3, %xmm2, %xmm2         # + tail products
    vmulsd  %xmm0, %xmm2, %xmm2         # * alpha
    vaddsd  (%rdx,%r10,8), %xmm2, %xmm2 # + w[i]
    vmovsd  %xmm2, (%rdx,%r10,8)
    add %rbx, %rax
    inc %r10
    cmp %rdi, %r10
    jl  .Lg3_row

    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
