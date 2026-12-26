    .text
    .globl mvt
    .type mvt,@function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[j] += sum_i A[i*n+j] * y_2[i]

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # move incoming args into stable registers
    mov  %rdi, %r15        # r15 = n
    mov  %rsi, %r14        # r14 = x1
    mov  %rdx, %r13        # r13 = x2
    mov  %rcx, %r12        # r12 = y_1
    mov  %r8,  %rbx        # rbx = y_2
    # A stays in %r9

    # r8 = n rounded down to multiple of 4 (vector bound)
    mov  %r15, %r8
    and  $-4, %r8

    # r11 = row stride in bytes = n*8
    lea  0(,%r15,8), %r11

    # ---------------------------------------------------------
    # Loop 1: x1[i] += dot(A row i, y_1)
    # ---------------------------------------------------------
    mov  %r9,  %rdx         # rdx = row pointer, init A
    mov  %r14, %rsi         # rsi = x1 element pointer
    xor  %rcx, %rcx         # rcx = i

.L1_outer:
    cmp  %r15, %rcx
    jge  .L1_outer_end

    vxorpd %ymm0, %ymm0, %ymm0
    xor  %r10, %r10         # j = 0

.L1_inner_vec:
    cmp  %r8, %r10
    jge  .L1_inner_vec_end
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%r12,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add  $4, %r10
    jmp  .L1_inner_vec
.L1_inner_vec_end:

    # horizontal reduce ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L1_inner_scalar:
    cmp  %r15, %r10
    jge  .L1_inner_scalar_end
    vmovsd (%rdx,%r10,8), %xmm1
    vmovsd (%r12,%r10,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc  %r10
    jmp  .L1_inner_scalar
.L1_inner_scalar_end:

    vmovsd (%rsi), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)

    add  $8, %rsi
    add  %r11, %rdx
    inc  %rcx
    jmp  .L1_outer
.L1_outer_end:

    # ---------------------------------------------------------
    # Loop 2: x2[j] += A[i*n+j] * y_2[i]  (transpose multiply)
    # ---------------------------------------------------------
    mov  %r9,  %rdx         # rdx = row pointer, init A
    mov  %rbx, %rsi         # rsi = y_2 element pointer
    xor  %rcx, %rcx         # rcx = i

.L2_outer:
    cmp  %r15, %rcx
    jge  .L2_outer_end

    vmovsd (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor  %r10, %r10         # j = 0

.L2_inner_vec:
    cmp  %r8, %r10
    jge  .L2_inner_vec_end
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r10,8)
    add  $4, %r10
    jmp  .L2_inner_vec
.L2_inner_vec_end:

.L2_inner_scalar:
    cmp  %r15, %r10
    jge  .L2_inner_scalar_end
    vmovsd (%rdx,%r10,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r13,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%r10,8)
    inc  %r10
    jmp  .L2_inner_scalar
.L2_inner_scalar_end:

    add  $8, %rsi
    add  %r11, %rdx
    inc  %rcx
    jmp  .L2_outer
.L2_outer_end:

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size mvt, .-mvt
