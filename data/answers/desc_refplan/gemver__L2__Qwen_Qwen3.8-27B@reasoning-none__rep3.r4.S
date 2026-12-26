.text
.globl gemver
.p2align 4

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
#   rdi  = n
#   rsi  = A
#   rdx  = u1
#   rcx  = v1
#   r8   = u2
#   r9   = v2
#   xmm0 = alpha
#   xmm1 = beta
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

gemver:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11
    sub     rsp, 48

    # Save parameters to local slots
    mov     rax, rdi
    mov     [rbp-8], rax        # n
    mov     rax, rsi
    mov     [rbp-16], rax       # A
    mov     rax, rdx
    mov     [rbp-24], rax       # u1
    mov     rax, rcx
    mov     [rbp-32], rax       # v1
    mov     rax, r8
    mov     [rbp-40], rax       # u2
    mov     rax, r9
    mov     [rbp-48], rax       # v2
    movsd   [rbp-56], xmm0      # alpha
    movsd   [rbp-64], xmm1      # beta

    # Load w, x, y, z from original stack locations
    # After: push rbp (rsp -= 8), then 7 more pushes (rsp -= 56), then sub rsp, 48
    # rbp = original_rsp - 8
    # original_rsp = rbp + 8
    # w at [original_rsp + 8] = [rbp + 16]
    # x at [original_rsp + 16] = [rbp + 24]
    # y at [original_rsp + 24] = [rbp + 32]
    # z at [original_rsp + 32] = [rbp + 40]
    mov     r10, [rbp+16]       # w
    mov     r11, [rbp+24]       # x
    mov     rbx, [rbp+32]       # y
    mov     r12, [rbp+40]       # z

    # Load other params into registers
    mov     r15, [rbp-8]        # n
    mov     r13, [rbp-16]       # A
    mov     r14, [rbp-24]       # u1
    mov     rcx, [rbp-32]       # v1
    mov     r8,  [rbp-40]       # u2
    mov     r9,  [rbp-48]       # v2

    # nvec = n & ~3
    mov     rax, r15
    and     rax, -4
    mov     [rbp-72], rax       # nvec

    # STEP 1: A += u1 v1^T + u2 v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     rsi, rsi            # row index i
    mov     rdx, [rbp-72]      # nvec
.s1_outer:
    cmp     rsi, r15
    jae     .s1_done
    # i in rsi
    mov     rax, rsi
    shl     rax, 3              # rax = i*8 (byte offset for u1[i], u2[i])
    movsd   xmm4, [r14 + rax]  # u1[i]
    movsd   xmm5, [r8 + rax]   # u2[i]
    # Row pointer: A + i*n
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[i][0]
    # Vector part
    xor     rdi, rdi
.s1_vec:
    cmp     rdi, rdx
    jae     .s1_scal
    movupd  ymm0, [rcx + rdi*8]    # v1[rdi..rdi+3]
    movupd  ymm1, [r9 + rdi*8]     # v2[rdi..rdi+3]
    movupd  ymm2, [rax + rdi*8]    # A[i][rdi..rdi+3]
    vbroadcastsd ymm3, xmm4        # u1[i] broadcast
    vmulpd  ymm3, ymm3, ymm0       # u1[i] * v1[rdi..]
    vbroadcastsd ymm4, xmm5        # u2[i] broadcast
    vmulpd  ymm4, ymm4, ymm1       # u2[i] * v2[rdi..]
    vaddpd  ymm3, ymm3, ymm4       # sum
    vaddpd  ymm2, ymm2, ymm3       # A[i][rdi..] += ...
    movupd  [rax + rdi*8], ymm2
    add     rdi, 4
    jmp     .s1_vec
.s1_scal:
    mov     rdi, rdx
.s1_scal_l:
    cmp     rdi, r15
    jae     .s1_next
    movsd   xmm0, [rcx + rdi*8]
    vmulsd  xmm0, xmm4, xmm0
    movsd   xmm1, [r9 + rdi*8]
    vmulsd  xmm1, xmm5, xmm1
    vaddsd  xmm0, xmm0, xmm1
    movsd   xmm2, [rax + rdi*8]
    vaddsd  xmm2, xmm2, xmm0
    movsd   [rax + rdi*8], xmm2
    add     rdi, 1
    jmp     .s1_scal_l
.s1_next:
    add     rsi, 1
    jmp     .s1_outer
.s1_done:

    # STEP 2: x += beta * A^T y
    # For each row r: x[c] += beta * y[r] * A[r][c]
    xor     rsi, rsi            # row index r
.s2_outer:
    cmp     rsi, r15
    jae     .s2_done
    movsd   xmm4, [rbx + rsi*8] # y[r]
    movsd   xmm5, [rbp-64]      # beta
    vmulsd  xmm5, xmm5, xmm4    # xmm5 = beta * y[r]
    # Row pointer
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[r][0]
    xor     rdi, rdi
.s2_vec:
    cmp     rdi, [rbp-72]
    jae     .s2_scal
    vbroadcastsd ymm0, xmm5     # beta*y[r] broadcast
    movupd  ymm1, [rax + rdi*8]
    vmulpd  ymm0, ymm0, ymm1
    movupd  ymm2, [r11 + rdi*8]
    vaddpd  ymm2, ymm2, ymm0
    movupd  [r11 + rdi*8], ymm2
    add     rdi, 4
    jmp     .s2_vec
.s2_scal:
    mov     rdi, [rbp-72]
.s2_scal_l:
    cmp     rdi, r15
    jae     .s2_next
    movsd   xmm0, [rax + rdi*8]
    vmulsd  xmm0, xmm5, xmm0
    movsd   xmm1, [r11 + rdi*8]
    vaddsd  xmm1, xmm1, xmm0
    movsd   [r11 + rdi*8], xmm1
    add     rdi, 1
    jmp     .s2_scal_l
.s2_next:
    add     rsi, 1
    jmp     .s2_outer
.s2_done:

    # STEP 3: x += z
    xor     rdi, rdi
    mov     rdx, [rbp-72]
.s3_vec:
    cmp     rdi, rdx
    jae     .s3_scal
    movupd  ymm0, [r11 + rdi*8]
    movupd  ymm1, [r12 + rdi*8]
    vaddpd  ymm0, ymm0, ymm1
    movupd  [r11 + rdi*8], ymm0
    add     rdi, 4
    jmp     .s3_vec
.s3_scal:
    mov     rdi, rdx
.s3_scal_l:
    cmp     rdi, r15
    jae     .s3_done
    movsd   xmm0, [r11 + rdi*8]
    movsd   xmm1, [r12 + rdi*8]
    vaddsd  xmm0, xmm0, xmm1
    movsd   [r11 + rdi*8], xmm0
    add     rdi, 1
    jmp     .s3_scal_l
.s3_done:

    # STEP 4: w += alpha * A x
    # w[i] += alpha * dot(A[i][:], x)
    xor     rsi, rsi
    mov     rdx, [rbp-72]
.s4_outer:
    cmp     rsi, r15
    jae     .s4_done
    # Row pointer
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[i][0]
    # Dot product: sum over j of A[i][j] * x[j]
    xorpd   xmm0, xmm0
    xor     rdi, rdi
.s4_vec:
    cmp     rdi, rdx
    jae     .s4_scal
    movupd  ymm1, [rax + rdi*8]   # A[i][rdi..rdi+3]
    movupd  ymm2, [r11 + rdi*8]   # x[rdi..rdi+3]
    vmulpd  ymm1, ymm1, ymm2
    # Horizontal sum of 4 lanes in ymm1
    vextractf128 xmm3, ymm1, 0
    vextractf128 xmm4, ymm1, 1
    vaddpd   xmm3, xmm3, xmm4    # now 2 doubles: (a0+a2), (a1+a3)
    vhaddpd  xmm3, xmm3, xmm3
    # xmm3[0] = sum of 4 products
    vaddsd   xmm0, xmm0, xmm3
    add      rdi, 4
    jmp      .s4_vec
.s4_scal:
    mov     rdi, rdx
.s4_scal_l:
    cmp     rdi, r15
    jae     .s4_next
    movsd   xmm1, [rax + rdi*8]
    movsd   xmm2, [r11 + rdi*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rdi, 1
    jmp     .s4_scal_l
.s4_next:
    # w[rsi] += alpha * dot
    movsd   xmm1, [rbp-56]       # alpha
    vmulsd  xmm1, xmm1, xmm0     # alpha * dot
    movsd   xmm2, [r10 + rsi*8]  # w[rsi]
    vaddsd  xmm2, xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    add     rsi, 1
    jmp     .s4_outer
.s4_done:

    # Epilogue
    add     rsp, 48
    pop     r11
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
