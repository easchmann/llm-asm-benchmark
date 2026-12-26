# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, u1=%rdx, v1=%rcx,
#           u2=%r8, v2=%r9, w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)

    .text
    .globl gemver
    .type gemver, @function

gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # stack args now at 48/56/64/72(%rsp)
    mov  48(%rsp), %r10          # w
    mov  56(%rsp), %r11          # x
    mov  64(%rsp), %rbx          # y
    mov  72(%rsp), %r12          # z

    mov  %rdi, %r15
    and  $-4, %r15               # r15 = n & -4 (vector part length)

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    mov  %rsi, %r13              # r13 -> beginning of current row of A
    xor  %r14d, %r14d            # i = 0
.Lstep1_row:
    cmp  %rdi, %r14
    jge  .Lstep1_done
    vbroadcastsd (%rdx,%r14,8), %ymm2      # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm3       # u2[i]
    xor  %eax, %eax              # j = 0
.Lstep1_vec:
    cmp  %r15, %rax
    jae  .Lstep1_tail
    vmovupd (%r13,%rax,8), %ymm4           # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5           # v1[j..]
    vmulpd %ymm5, %ymm2, %ymm7             # u1[i]*v1[j]
    vaddpd %ymm7, %ymm4, %ymm4
    vmovupd (%r9,%rax,8), %ymm5            # v2[j..]
    vmulpd %ymm5, %ymm3, %ymm7             # u2[i]*v2[j]
    vaddpd %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add  $4, %rax
    jmp  .Lstep1_vec
.Lstep1_tail:
    cmp  %rdi, %rax
    jae  .Lstep1_next
    vmovsd (%r13,%rax,8), %xmm4
    vmovsd (%rcx,%rax,8), %xmm5
    vmulsd %xmm5, %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc  %rax
    jmp  .Lstep1_tail
.Lstep1_next:
    inc  %r14
    lea  (%r13,%rdi,8), %r13               # next row
    jmp  .Lstep1_row
.Lstep1_done:

# ------------------------------------------------------------------
# Step 2: x[c] += beta * sum_r A[r][c] * y[r]
#         (row-by-row: broadcast beta*y[r], vector axpy on x)
# ------------------------------------------------------------------
    mov  %rsi, %r13              # r13 -> current row of A (updated)
    xor  %r14d, %r14d            # r = 0
.Lstep2_row:
    cmp  %rdi, %r14
    jge  .Lstep2_done
    vmovsd (%rbx,%r14,8), %xmm2            # y[r]
    vmulsd %xmm1, %xmm2, %xmm2             # t = beta * y[r]
    vbroadcastsd %xmm2, %ymm2
    xor  %eax, %eax
.Lstep2_vec:
    cmp  %r15, %rax
    jae  .Lstep2_tail
    vmovupd (%r13,%rax,8), %ymm4           # A[r][c..]
    vmovupd (%r11,%rax,8), %ymm5           # x[c..]
    vmulpd %ymm4, %ymm2, %ymm6             # t * A[r][c]
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Lstep2_vec
.Lstep2_tail:
    cmp  %rdi, %rax
    jae  .Lstep2_next
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd %xmm4, %xmm2, %xmm4             # t * A[r][c]
    vaddsd (%r11,%rax,8), %xmm4, %xmm4     # + x[c]
    vmovsd %xmm4, (%r11,%rax,8)
    inc  %rax
    jmp  .Lstep2_tail
.Lstep2_next:
    inc  %r14
    lea  (%r13,%rdi,8), %r13
    jmp  .Lstep2_row
.Lstep2_done:

# ------------------------------------------------------------------
# Step 3: x[c] += z[c]
# ------------------------------------------------------------------
    xor  %eax, %eax
.Lstep3_vec:
    cmp  %r15, %rax
    jae  .Lstep3_tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Lstep3_vec
.Lstep3_tail:
    cmp  %rdi, %rax
    jae  .Lstep3_all
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd (%r12,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    inc  %rax
    jmp  .Lstep3_tail
.Lstep3_all:

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * dot(A row i, updated x)
# ------------------------------------------------------------------
    mov  %rsi, %r13
    xor  %r14d, %r14d            # i = 0
.Lstep4_row:
    cmp  %rdi, %r14
    jge  .Lstep4_done
    vxorpd %ymm2, %ymm2, %ymm2             # 4-lane vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5             # scalar accumulator for tail
                                           # (kept separate: a VEX.128
                                           #  scalar add into %xmm2
                                           #  would zero ymm2[255:128]
                                           #  and destroy d2/d3)
    xor  %eax, %eax
.Lstep4_vec:
    cmp  %r15, %rax
    jae  .Lstep4_tail
    vmovupd (%r13,%rax,8), %ymm6
    vmovupd (%r11,%rax,8), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    add  $4, %rax
    jmp  .Lstep4_vec
.Lstep4_tail:
    cmp  %rdi, %rax
    jae  .Lstep4_reduce
    vmovsd (%r13,%rax,8), %xmm6
    vmulsd (%r11,%rax,8), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    inc  %rax
    jmp  .Lstep4_tail
.Lstep4_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2              # [d0+d2, d1+d3]
    vhaddpd %xmm2, %xmm2, %xmm2             # full sum in both lanes
    vaddsd %xmm5, %xmm2, %xmm2              # add scalar tail part
    vmulsd %xmm2, %xmm0, %xmm2              # alpha * d
    vaddsd (%r10,%r14,8), %xmm2, %xmm2      # + w[i]
    vmovsd %xmm2, (%r10,%r14,8)
    inc  %r14
    lea  (%r13,%rdi,8), %r13
    jmp  .Lstep4_row
.Lstep4_done:

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    vzeroupper
    ret

    .size gemver, .-gemver
