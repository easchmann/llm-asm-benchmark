.code64
.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V ABI:
#   rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
#   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

gemver:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 32

    # After 6 pushes (48) + sub 32, original stack args are at:
    #   [rsp+88]=w, [rsp+96]=x, [rsp+104]=y, [rsp+112]=z
    # Local slots:
    #   [rsp+0]=v2, [rsp+8]=alpha, [rsp+16]=beta

    mov  [rsp], r9              # save v2
    movq xmm0, 8(%rsp)          # save alpha
    movq xmm1, 16(%rsp)         # save beta
    mov  rbx, rdi               # rbx = n
    mov  r12, rsi               # r12 = A
    mov  r13, 88(%rsp)          # r13 = w
    mov  r14, 96(%rsp)          # r14 = x
    mov  r15, 104(%rsp)         # r15 = y
    mov  rbp, 112(%rsp)         # rbp = z
    # rsi=u1, rdx=v1, rcx=u2 still in registers for phase 1

    # ================================================================
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    mov  rax, rbx               # rax = n
    xor  rdi, rdi              # i = 0

.Lp1_outer:
    cmp  rdi, rax
    jge  .Lp1_done

    vbroadcastsd ymm0, (%rsi,%rdi,8)   # ymm0 = u1[i] broadcast
    vbroadcastsd ymm1, (%rcx,%rdi,8)   # ymm1 = u2[i] broadcast

    mov  r8, rdi
    imul r8, rbx                # r8 = i * n
    shl  r8, 3
    lea  r8, (r8,1)(%r12)       # r8 = &A[i*n]

    mov  r9, rdx                # r9 = v1
    mov  r10, (%rsp)            # r10 = v2

    mov  r11, rbx
    shr  r11, 3                 # r11 = n/8

.Lp1_vec:
    test r11, r11
    je   .Lp1_tail
    vmovupd ymm2, (%r9)         # v1[j..j+7]
    vmovupd ymm3, (%r10)       # v2[j..j+7]
    vmulpd  ymm2, ymm0, ymm2   # u1[i] * v1_vec
    vmulpd  ymm3, ymm1, ymm3   # u2[i] * v2_vec
    vaddpd  ymm2, ymm2, ymm3   # sum
    vaddpd  ymm2, ymm2, (%r8)  # A += sum
    vmovupd (%r8), ymm2
    add   r8, 64
    add   r9, 64
    add   r10, 64
    dec   r11
    jmp   .Lp1_vec

.Lp1_tail:
    mov  r11, rbx
    and  r11, 7                 # n % 8

.Lp1_tail_loop:
    test r11, r11
    je   .Lp1_next_row
    vmovsd  xmm2, (%r9)
    vmovsd  xmm3, (%r10)
    vmulpd  xmm2, xmm0, xmm2
    vmulpd  xmm3, xmm1, xmm3
    vaddpd  xmm2, xmm2, xmm3
    vaddpd  xmm2, xmm2, (%r8)
    vmovsd  (%r8), xmm2
    add   r8, 8
    add   r9, 8
    add   r10, 8
    dec   r11
    jmp   .Lp1_tail_loop

.Lp1_next_row:
    inc  rdi
    jmp  .Lp1_outer
.Lp1_done:

    # ================================================================
    # Phase 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j*n + i] * y[j]
    # ================================================================
    mov  rax, rbx               # rax = n
    xor  rdi, rdi              # column offset = 0

.Lp2_outer:
    mov  rsi, rax
    sub  rsi, rdi
    cmp  rsi, 8
    jl   .Lp2_scalar

    # --- Vector: 8 columns at once ---
    vxorpd ymm0, ymm0, ymm0    # accumulator = 0

    mov  r8, r12
    mov  r9, rdi
    shl  r9, 3
    lea  r8, (r9,1)(%r12)      # r8 = &A[0*n + rdi]

    mov  r9, rbx
    shl  r9, 3                  # row stride = n*8

    mov  r10, r15              # r10 = y
    mov  rcx, rbx              # rcx = n

.Lp2_vec:
    test rcx, rcx
    je   .Lp2_vec_done
    vmovupd    ymm1, (%r8)     # A[j*n+rdi .. rdi+7]
    vbroadcastsd ymm2, (%r10) # y[j]
    vmulpd     ymm1, ymm1, ymm2
    vaddpd     ymm0, ymm0, ymm1
    add   r8, r9
    add   r10, 8
    dec   rcx
    jmp   .Lp2_vec

.Lp2_vec_done:
    # x[rdi..rdi+7] += beta * acc + z[rdi..rdi+7]
    mov  r8, r14               # x
    mov  r9, rdi
    shl  r9, 3
    lea  r8, (r9,1)(%r14)

    mov  r9, rbp               # z
    mov  r10, rdi
    shl  r10, 3
    lea  r9, (r10,1)(%rbp)

    vmovsd  xmm1, 16(%rsp)    # beta
    vbroadcastsd ymm1, xmm1
    vmulpd  ymm1, ymm0, ymm1  # beta * acc
    vaddpd  ymm1, ymm1, (%r8) # + x
    vaddpd  ymm1, ymm1, (%r9) # + z
    vmovupd (%r8), ymm1

    add  rdi, 8
    jmp  .Lp2_outer

.Lp2_scalar:
    cmp  rdi, rax
    jge  .Lp2_done

    # --- Scalar: one column at a time ---
    vxorpd xmm0, xmm0, xmm0    # acc = 0

    mov  r8, r12
    mov  r9, rdi
    shl  r9, 3
    lea  r8, (r9,1)(%r12)      # &A[0*n + rdi]

    mov  r9, rbx
    shl  r9, 3
    mov  r10, r15              # y
    mov  rcx, rbx

.Lp2_s_inner:
    test rcx, rcx
    je   .Lp2_s_done
    vmovsd  xmm1, (%r8)
    vmulsd  xmm1, xmm1, (%r10)
    vaddsd  xmm0, xmm0, xmm1
    add   r8, r9
    add   r10, 8
    dec   rcx
    jmp   .Lp2_s_inner

.Lp2_s_done:
    mov  r8, r14
    mov  r9, rdi
    shl  r9, 3
    lea  r8, (r9,1)(%r14)      # &x[rdi]

    mov  r9, rbp
    mov  r10, rdi
    shl  r10, 3
    lea  r9, (r10,1)(%rbp)     # &z[rdi]

    vmulsd  xmm1, xmm0, 16(%rsp) # beta * acc
    vaddsd  xmm1, (%r8), xmm1    # x[rdi] + beta*acc
    vaddsd  xmm1, xmm1, (%r9)    # + z[rdi]
    vmovsd  (%r8), xmm1

    inc  rdi
    jmp  .Lp2_scalar
.Lp2_done:

    # ================================================================
    # Phase 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i*n + j] * x[j]
    # ================================================================
    mov  rax, rbx
    xor  rdi, rdi              # row index

.Lp3_outer:
    cmp  rdi, rax
    jge  .Lp3_done

    vxorpd ymm0, ymm0, ymm0   # vector acc
    vxorpd xmm1, xmm1, xmm1   # scalar tail acc

    mov  r8, rdi
    imul r8, rbx
    shl  r8, 3
    lea  r8, (r8,1)(%r12)     # r8 = &A[i*n]

    mov  r9, r14               # r9 = x
    mov  rcx, rbx
    shr  rcx, 3                # n/8

.Lp3_vec:
    test rcx, rcx
    je   .Lp3_tail
    vmovupd ymm2, (%r8)       # A[i*n+j .. j+7]
    vmovupd ymm3, (%r9)      # x[j..j+7]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    add   r8, 64
    add   r9, 64
    dec   rcx
    jmp   .Lp3_vec

.Lp3_tail:
    mov  rcx, rbx
    and  rcx, 7

.Lp3_tail_loop:
    test rcx, rcx
    je   .Lp3_tail_done
    vmovsd  xmm2, (%r8)
    vmulsd  xmm2, xmm2, (%r9)
    vaddsd  xmm1, xmm1, xmm2
    add   r8, 8
    add   r9, 8
    dec   rcx
    jmp   .Lp3_tail_loop

.Lp3_tail_done:
    # Horizontal sum of ymm0 (8 doubles) -> scalar
    vextractf128 xmm2, ymm0, 1
    vaddpd     xmm0, xmm0, xmm2    # [s0+s4, s1+s5, s2+s6, s3+s7]
    vshufpd    xmm2, xmm0, 0x4E   # [s1+s5, s0+s4, s3+s7, s2+s6]
    vaddpd     xmm0, xmm0, xmm2    # [a, a, b, b] where a=s0+s1+s4+s5, b=s2+s3+s6+s7
    vpermilpd  xmm2, xmm0, 0x4E   # [b, b, a, a]
    vaddsd     xmm0, xmm0, xmm2    # low = a+b = vector sum
    vaddsd     xmm0, xmm0, xmm1    # add scalar tail

    # w[i] += alpha * total
    mov  r8, r13               # w
    mov  r9, rdi
    shl  r9, 3
    lea  r8, (r9,1)(%r13)     # &w[i]

    vmulsd  xmm2, xmm0, 8(%rsp)   # alpha * total
    vaddsd  xmm2, (%r8), xmm2     # w[i] + alpha*total
    vmovsd  (%r8), xmm2

    inc  rdi
    jmp  .Lp3_outer
.Lp3_done:

    # Epilogue
    vzeroupper
    add  rsp, 32
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

.section .note.GNU-stack,"",@progbits
