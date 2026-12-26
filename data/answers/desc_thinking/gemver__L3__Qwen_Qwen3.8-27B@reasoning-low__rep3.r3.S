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
#   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z  (at entry)

gemver:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 64

    # Save stack args and v2 to local slots
    # After push rbp: rbp+8=ret, rbp+16=w, rbp+24=x, rbp+32=y, rbp+40=z
    mov  [rbp-48], r9             # v2
    mov  [rbp-56], [rbp+16]       # w
    mov  [rbp-64], [rbp+24]       # x
    mov  [rbp-72], [rbp+32]       # y
    mov  [rbp-80], [rbp+40]       # z

    # Save callee-saved xmm6/xmm7, load alpha/beta
    movq [rbp-88], xmm6
    movq [rbp-96], xmm7
    vmovq xmm6, xmm0              # xmm6 = alpha
    vmovq xmm7, xmm1              # xmm7 = beta

    # Persistent registers
    mov  rbx, rdi                 # rbx = n
    mov  r12, rsi                 # r12 = A
    mov  r13, rdx                 # r13 = u1
    mov  r14, rcx                 # r14 = v1
    mov  r15, r8                  # r15 = u2

    # ================================================================
    # Phase 1: A += outer(u1,v1) + outer(u2,v2)
    #   A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    mov  rax, rbx                 # rax = n
    mov  rdi, 0                   # i = 0

.Lp1_outer:
    cmp  rdi, rax
    jge  .Lp1_done

    vbroadcastsd ymm0, [r13 + rdi*8]  # ymm0 = u1[i] broadcast
    vbroadcastsd ymm1, [r15 + rdi*8]  # ymm1 = u2[i] broadcast

    # r8 = &A[i*n]
    mov  r8, rdi
    imul r8, rbx                 # r8 = i * n
    shl  r8, 3                   # r8 = i * n * 8
    lea  r8, [r12 + r8]

    mov  r9,  r14                 # r9 = v1
    mov  r10, [rbp-48]           # r10 = v2

    # Vector inner loop: n/8 iterations of 8 doubles
    mov  rcx, rbx
    shr  rcx, 3

.Lp1_vec:
    test rcx, rcx
    je   .Lp1_scalar
    vmovupd ymm2, [r9]           # v1[j..j+7]
    vmovupd ymm3, [r10]         # v2[j..j+7]
    vmovupd ymm4, [r8]          # A[i*n+j .. j+7]
    vmulpd  ymm5, ymm0, ymm2    # u1[i] * v1_vec
    vmulpd  ymm2, ymm1, ymm3    # u2[i] * v2_vec
    vaddpd  ymm2, ymm2, ymm5    # combined
    vaddpd  ymm4, ymm4, ymm2    # A += combined
    vmovupd [r8], ymm4
    add   r8, 64
    add   r9, 64
    add   r10, 64
    dec   rcx
    jmp   .Lp1_vec

.Lp1_scalar:
    mov  rcx, rbx
    and  rcx, 7                  # n % 8

.Lp1_s:
    test rcx, rcx
    je   .Lp1_s_done
    vmovsd  xmm2, [r9]
    vmovsd  xmm3, [r10]
    vmovsd  xmm4, [r8]
    vmulpd  xmm5, xmm0, xmm2    # u1[i]*v1[rem]
    vmulpd  xmm2, xmm1, xmm3    # u2[i]*v2[rem]
    vaddsd  xmm2, xmm2, xmm5
    vaddsd  xmm4, xmm4, xmm2
    vmovsd  [r8], xmm4
    add   r8, 8
    add   r9, 8
    add   r10, 8
    dec   rcx
    jmp   .Lp1_s

.Lp1_s_done:
    inc  rdi
    jmp  .Lp1_outer
.Lp1_done:

    # ================================================================
    # Phase 2: x += beta * (A^T * y) + z
    #   x[i] += beta * sum_j(A[j*n+i]*y[j]) + z[i]
    # Vectorize over i (process 8 columns at a time)
    # ================================================================
    mov  rax, rbx                 # rax = n
    mov  rdi, 0                   # rdi = column index

.Lp2_outer:
    mov  rsi, rax
    sub  rsi, rdi
    cmp  rsi, 8
    jl   .Lp2_s_col

    # --- Vector path: 8 columns at once ---
    vxorpd ymm0, ymm0, ymm0      # accumulator = 0

    # r8 = &A[rdi] (first element of column rdi in row 0)
    mov  r8, r12
    mov  r9, rdi
    shl  r9, 3
    lea  r8, [r8 + r9]

    mov  r9, rbx
    shl  r9, 3                    # row stride = n*8 bytes

    mov  r10, [rbp-72]           # r10 = y
    mov  rcx, rax                 # rcx = n rows

.Lp2_vec:
    test rcx, rcx
    je   .Lp2_vec_done
    vmovupd    ymm1, [r8]        # A[j*n+rdi .. rdi+7]
    vbroadcastsd ymm2, [r10]     # y[j] broadcast
    vmulpd     ymm1, ymm1, ymm2
    vaddpd     ymm0, ymm0, ymm1
    add   r8, r9
    add   r10, 8
    dec   rcx
    jmp   .Lp2_vec

.Lp2_vec_done:
    # x[rdi..rdi+7] += beta * acc + z[rdi..rdi+7]
    mov  r8, [rbp-64]            # x
    mov  r9, rdi
    shl  r9, 3
    lea  r8, [r8 + r9]

    mov  r9, [rbp-80]            # z
    mov  r10, rdi
    shl  r10, 3
    lea  r9, [r9 + r10]

    vbroadcastsd ymm1, xmm7      # beta broadcast
    vmulpd     ymm1, ymm0, ymm1
    vmovupd    ymm2, [r8]        # x[rdi..rdi+7]
    vaddpd     ymm1, ymm1, ymm2
    vmovupd    ymm2, [r9]        # z[rdi..rdi+7]
    vaddpd     ymm1, ymm1, ymm2
    vmovupd    [r8], ymm1

    add  rdi, 8
    jmp  .Lp2_outer

.Lp2_s_col:
    cmp  rdi, rax
    jge  .Lp2_done

    # --- Scalar path: one column at a time ---
    vxorpd xmm0, xmm0, xmm0      # sum = 0

    mov  r8, r12
    mov  r9, rdi
    shl  r9, 3
    lea  r8, [r8 + r9]           # &A[rdi] in row 0

    mov  r9, rbx
    shl  r9, 3                   # row stride

    mov  r10, [rbp-72]          # y
    mov  rcx, rax                # n rows

.Lp2_s_inner:
    test rcx, rcx
    je   .Lp2_s_inner_done
    vmovsd  xmm1, [r8]
    vmulsd  xmm1, xmm1, [r10]
    vaddsd  xmm0, xmm0, xmm1
    add   r8, r9
    add   r10, 8
    dec   rcx
    jmp   .Lp2_s_inner

.Lp2_s_inner_done:
    mov  r8, [rbp-64]            # x
    mov  r9, rdi
    shl  r9, 3
    lea  r8, [r8 + r9]
    mov  r9, [rbp-80]           # z
    mov  r10, rdi
    shl  r10, 3
    lea  r9, [r9 + r10]

    vmulpd  xmm1, xmm0, xmm7    # beta * sum
    vaddsd  xmm1, [r8], xmm1    # x[i] + beta*sum
    vaddsd  xmm1, xmm1, [r9]    # + z[i]
    vmovsd  [r8], xmm1

    inc  rdi
    jmp  .Lp2_s_col
.Lp2_done:

    # ================================================================
    # Phase 3: w += alpha * A * x
    #   w[i] += alpha * sum_j(A[i*n+j]*x[j])
    # ================================================================
    mov  rax, rbx
    mov  rdi, 0                  # row index

.Lp3_outer:
    cmp  rdi, rax
    jge  .Lp3_done

    vxorpd ymm0, ymm0, ymm0     # vector accumulator

    # r8 = &A[i*n]
    mov  r8, rdi
    imul r8, rbx                 # r8 = i * n
    shl  r8, 3
    lea  r8, [r12 + r8]

    mov  r9, [rbp-64]            # r9 = x
    mov  rcx, rbx
    shr  rcx, 3                  # n/8

.Lp3_vec:
    test rcx, rcx
    je   .Lp3_scalar
    vmovupd ymm1, [r8]           # A[i*n+j .. j+7]
    vmovupd ymm2, [r9]          # x[j..j+7]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add   r8, 64
    add   r9, 64
    dec   rcx
    jmp   .Lp3_vec

.Lp3_scalar:
    mov  rcx, rbx
    and  rcx, 7

    vxorpd xmm1, xmm1, xmm1     # scalar remainder acc
.Lp3_s:
    test rcx, rcx
    je   .Lp3_s_done
    vmovsd  xmm2, [r8]
    vmulsd  xmm2, xmm2, [r9]
    vaddsd  xmm1, xmm1, xmm2
    add   r8, 8
    add   r9, 8
    dec   rcx
    jmp   .Lp3_s

.Lp3_s_done:
    # Horizontal sum of ymm0 (8 doubles -> scalar)
    vextractf128 xmm2, ymm0, 1
    vaddpd     xmm3, xmm0, xmm2    # 4 elements
    vshufpd    xmm2, xmm3, 0x4E   # swap halves
    vaddpd     xmm3, xmm3, xmm2    # [b0+b2, b1+b3, ...]
    movhlps    xmm2, xmm3
    vaddsd     xmm3, xmm3, xmm2    # scalar sum of vector part
    vaddsd     xmm3, xmm3, xmm1    # add scalar remainder

    # w[i] += alpha * total
    mov  r8, [rbp-56]            # w
    mov  r9, rdi
    shl  r9, 3
    lea  r8, [r8 + r9]

    vmulpd  xmm4, xmm3, xmm6    # alpha * sum
    vaddsd  xmm4, [r8], xmm4    # w[i] + alpha*sum
    vmovsd  [r8], xmm4

    inc  rdi
    jmp  .Lp3_outer
.Lp3_done:

    # ================================================================
    # Epilogue
    # ================================================================
    movq xmm6, [rbp-88]
    movq xmm7, [rbp-96]

    add  rsp, 64
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret

.section .note.GNU-stack,"",@progbits
