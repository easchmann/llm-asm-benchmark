# ---------------------------------------------------------------------------
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 calling convention:
#   rdi  : n              xmm0 : alpha
#   rsi  : A              xmm1 : beta
#   rdx  : u1             stack: w, x, y, z      (args 7..10)
#   rcx  : v1
#   r8   : u2
#   r9   : v2
#
# Uses AVX (256-bit) for the main loops, tail handled with scalar doubles.
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl gemver
    .type  gemver, @function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    vmovsd %xmm1, (%rsp)        # save beta   (local slot 0)
    vmovsd %xmm0, 8(%rsp)       # save alpha  (local slot 1)

    # stack-argument offsets (6 pushes + 16 byte frame = 64 bytes):
    #   w : 72(%rsp)   x : 80(%rsp)   y : 88(%rsp)   z : 96(%rsp)

    mov  %rdi, %rbx             # rbx = n
    mov  %rsi, %rbp             # rbp = A
    mov  %rdx, %r12             # r12 = u1
    mov  %rcx, %r13             # r13 = v1
    mov  %r8,  %r14             # r14 = u2
    mov  %r9,  %r15             # r15 = v2

# ===========================================================================
# Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]        (vectorized over j)
# ===========================================================================
    xor  %edi, %edi             # i = 0
.Lp1row:
    cmp  %rbx, %rdi
    jge  .Lp1done
    vbroadcastsd (%r12,%rdi,8), %ymm2     # u1[i] in all lanes
    vbroadcastsd (%r14,%rdi,8), %ymm3     # u2[i] in all lanes
    mov  %rdi, %rax
    imul %rbx, %rax                       # rax = i*n
    lea  (%rbp,%rax,8), %rsi              # rsi = &A[i][0]
    xor  %ecx, %ecx                       # j = 0
    mov  %rbx, %rdx
    and  $-4,  %rdx                       # 4-element main loop bound
.Lp1v:
    cmp  %rdx, %rcx
    jge  .Lp1t
    vmulpd (%r13,%rcx,8), %ymm2, %ymm4    # u1[i]*v1[j..j+3]
    vmulpd (%r15,%rcx,8), %ymm3, %ymm5    # u2[i]*v2[j..j+3]
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd (%rsi,%rcx,8), %ymm4, %ymm4    # += A[i][j..j+3]
    vmovupd %ymm4, (%rsi,%rcx,8)
    add  $4, %rcx
    jmp  .Lp1v
.Lp1t:
    cmp  %rbx, %rcx
    jge  .Lp1next
    vmulsd (%r13,%rcx,8), %xmm2, %xmm4
    vmulsd (%r15,%rcx,8), %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd (%rsi,%rcx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rsi,%rcx,8)
    inc  %rcx
    jmp  .Lp1t
.Lp1next:
    inc  %rdi
    jmp  .Lp1row
.Lp1done:

# ===========================================================================
# Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]
#           processed row by row so A is read contiguously:
#           for each j: x[i] += (beta*y[j]) * A[j][i]   (vectorized over i)
# ===========================================================================
    mov  80(%rsp), %rdx         # rdx = x   (kept through phases 3 and 4)
    mov  88(%rsp), %rsi         # rsi = y
    vbroadcastsd (%rsp), %ymm1  # ymm1 = beta broadcast
    xor  %r10d, %r10d           # j = 0
.Lp2j:
    cmp  %rbx, %r10
    jge  .Lp2done
    vbroadcastsd (%rsi,%r10,8), %ymm2     # y[j]
    vmulpd %ymm1, %ymm2, %ymm2            # c = beta*y[j]
    mov  %r10, %r11
    imul %rbx, %r11
    lea  (%rbp,%r11,8), %r11              # r11 = &A[j][0]
    xor  %r8d, %r8d                       # i = 0
    mov  %rbx, %r9
    and  $-4,  %r9
.Lp2v:
    cmp  %r9, %r8
    jge  .Lp2t
    vmulpd (%r11,%r8,8), %ymm2, %ymm4     # c * A[j][i..i+3]
    vaddpd (%rdx,%r8,8), %ymm4, %ymm4     # += x[i..i+3]
    vmovupd %ymm4, (%rdx,%r8,8)
    add  $4, %r8
    jmp  .Lp2v
.Lp2t:
    cmp  %rbx, %r8
    jge  .Lp2next
    vmulsd (%r11,%r8,8), %xmm2, %xmm4
    vaddsd (%rdx,%r8,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rdx,%r8,8)
    inc  %r8
    jmp  .Lp2t
.Lp2next:
    inc  %r10
    jmp  .Lp2j
.Lp2done:

# ===========================================================================
# Phase 3:  x[i] += z[i]
# ===========================================================================
    mov  96(%rsp), %rsi         # rsi = z
    xor  %r8d, %r8d
    mov  %rbx, %r9
    and  $-4,  %r9
.Lp3v:
    cmp  %r9, %r8
    jge  .Lp3t
    vmovupd (%rdx,%r8,8), %ymm4
    vaddpd (%rsi,%r8,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r8,8)
    add  $4, %r8
    jmp  .Lp3v
.Lp3t:
    cmp  %rbx, %r8
    jge  .Lp3done
    vmovsd (%rdx,%r8,8), %xmm4
    vaddsd (%rsi,%r8,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rdx,%r8,8)
    inc  %r8
    jmp  .Lp3t
.Lp3done:

# ===========================================================================
# Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]          (dot product)
# ===========================================================================
    mov  72(%rsp), %r15         # r15 = w
    vbroadcastsd 8(%rsp), %ymm0 # ymm0 = alpha broadcast
    xor  %r10d, %r10d           # i = 0
.Lp4i:
    cmp  %rbx, %r10
    jge  .Lalldone
    mov  %r10, %r11
    imul %rbx, %r11
    lea  (%rbp,%r11,8), %r11              # r11 = &A[i][0]
    vxorpd %ymm6, %ymm6, %ymm6            # vector accumulator (4 lanes)
    vxorpd %ymm9, %ymm9, %ymm9            # scalar (tail) accumulator
    xor  %r8d, %r8d                       # j = 0
    mov  %rbx, %r9
    and  $-4,  %r9
.Lp4v:
    cmp  %r9, %r8
    jge  .Lp4t
    vmovupd (%rdx,%r8,8), %ymm4           # x[j..j+3]
    vmulpd (%r11,%r8,8), %ymm4, %ymm4     # * A[i][j..j+3]
    vaddpd %ymm4, %ymm6, %ymm6
    add  $4, %r8
    jmp  .Lp4v
.Lp4t:
    cmp  %rbx, %r8
    jge  .Lp4red
    vmovsd (%rdx,%r8,8), %xmm4            # x[j]
    vmulsd (%r11,%r8,8), %xmm4, %xmm4     # * A[i][j]
    vaddsd %xmm4, %xmm9, %xmm9
    inc  %r8
    jmp  .Lp4t
.Lp4red:
    # horizontal reduction of ymm6: total_vec = s0+s1+s2+s3
    vextractf128 $1, %ymm6, %xmm7         # xmm7 = [s2, s3]
    vaddpd %xmm7, %xmm6, %xmm7            # xmm7 = [s0+s2, s1+s3]
    vhaddpd %xmm7, %xmm7, %xmm7           # xmm7[0] = (s0+s2)+(s1+s3)
    vaddsd %xmm9, %xmm7, %xmm7            # + tail partial sum
    vmulsd %xmm0, %xmm7, %xmm7            # * alpha
    vaddsd (%r15,%r10,8), %xmm7, %xmm7    # + w[i]
    vmovsd %xmm7, (%r15,%r10,8)           # w[i] = result
    inc  %r10
    jmp  .Lp4i
.Lalldone:
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    xor  %eax, %eax
    ret
    .size gemver, .-gemver
