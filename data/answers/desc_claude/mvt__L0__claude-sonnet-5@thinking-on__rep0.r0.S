    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 arguments:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

mvt:
    push    %r12
    push    %r13

    # ---------------------------------------------------------
    # First loop:
    # for i in 0..n-1:
    #     sum = x1[i]
    #     for j in 0..n-1: sum += A[i*n+j]*y_1[j]
    #     x1[i] = sum
    # ---------------------------------------------------------
    xor     %r10, %r10            # i = 0
.L1_i:
    cmp     %rdi, %r10
    jge     .L1_end

    mov     %r10, %rax
    imul    %rdi, %rax            # rax = i*n
    lea     (%r9,%rax,8), %r12    # r12 = row pointer A + i*n

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator
    mov     %rdi, %r13
    and     $-4, %r13             # r13 = n rounded down to multiple of 4
    xor     %r11, %r11            # j = 0
.L1_jv:
    cmp     %r13, %r11
    jge     .L1_jv_end
    vmovupd (%r12,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $4, %r11
    jmp     .L1_jv
.L1_jv_end:

    # horizontal sum of ymm0 into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L1_js:
    cmp     %rdi, %r11
    jge     .L1_js_end
    vmovsd  (%r12,%r11,8), %xmm1
    vmovsd  (%rcx,%r11,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc     %r11
    jmp     .L1_js
.L1_js_end:

    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    inc     %r10
    jmp     .L1_i
.L1_end:

    # ---------------------------------------------------------
    # Second loop (loops swapped for vectorization):
    # for j in 0..n-1:
    #     yj = y_2[j]
    #     for i in 0..n-1: x2[i] += A[j*n+i]*yj
    # ---------------------------------------------------------
    xor     %r11, %r11            # j = 0
.L2_j:
    cmp     %rdi, %r11
    jge     .L2_end

    mov     %r11, %rax
    imul    %rdi, %rax            # rax = j*n
    lea     (%r9,%rax,8), %r12    # r12 = row pointer A + j*n

    vbroadcastsd (%r8,%r11,8), %ymm0   # yj broadcast across ymm0

    mov     %rdi, %r13
    and     $-4, %r13
    xor     %r10, %r10            # i = 0
.L2_iv:
    cmp     %r13, %r10
    jge     .L2_iv_end
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%r12,%r10,8), %ymm2
    vfmadd231pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%r10,8)
    add     $4, %r10
    jmp     .L2_iv
.L2_iv_end:

.L2_is:
    cmp     %rdi, %r10
    jge     .L2_is_end
    vmovsd  (%rdx,%r10,8), %xmm1
    vmovsd  (%r12,%r10,8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%r10,8)
    inc     %r10
    jmp     .L2_is
.L2_is_end:

    inc     %r11
    jmp     .L2_j
.L2_end:

    pop     %r13
    pop     %r12
    vzeroupper
    ret

    .size mvt, .-mvt
