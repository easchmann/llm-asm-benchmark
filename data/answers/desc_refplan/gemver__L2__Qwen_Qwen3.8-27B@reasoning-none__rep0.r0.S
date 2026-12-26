.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    64(%rsp), %r10   # w
    movq    72(%rsp), %r11   # x
    movq    80(%rsp), %rbx   # y
    movq    88(%rsp), %r12   # z

    movq    %rdi, %r14       # n
    movq    %rdi, %r15
    andq    $-4, %r15        # n & -4

    # STEP 1: A += u1*v1^T + u2*v2^T
    leaq    0(%rsi), %r13    # r13 = A row ptr
    xorl    %eax, %eax       # i = 0
    cmpq    %rdi, %rax
    je      .L1_done

.L1_row:
    vbroadcastsd (%rdx,%rax,8), %ymm5   # u1[i]
    vbroadcastsd (%r8,%rax,8), %ymm6    # u2[i]

    # Vector part
    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L1_vec_done
    movq    %r13, %r10       # r10 = A row ptr (temp)
    movq    %rcx, %r11       # r11 = v1 ptr (temp, will restore x later)
    movq    %r9, %r12        # r12 = v2 ptr (temp, will restore z later)

.L1_iv:
    vmovupd   0(%r10), %ymm2
    vmovupd   0(%r11), %ymm3
    vmovupd   0(%r12), %ymm4
    vmulpd    %ymm3, %ymm5, %ymm3
    vmulpd    %ymm4, %ymm6, %ymm4
    vaddpd    %ymm2, %ymm3, %ymm2
    vaddpd    %ymm2, %ymm4, %ymm2
    vmovupd   %ymm2, 0(%r10)
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %r12
    decq    %r14
    jnz     .L1_iv

.L1_vec_done:
    movq    %r15, %r14
.L1_sl:
    cmpq    %r14, %rdi
    jge     .L1_sd
    movsd   0(%rcx,%r14,8), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3
    movsd   0(%r9,%r14,8), %xmm4
    vmulsd  %xmm6, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   0(%r13,%r14,8), %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    movsd   %xmm7, 0(%r13,%r14,8)
    incq    %r14
    jmp     .L1_sl

.L1_sd:
    addq    %rdi, %r13
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_row
.L1_done:

    # Restore r11 = x, r12 = z (they were modified)
    movq    72(%rsp), %r11
    movq    88(%rsp), %r12

    # STEP 2: x += beta * A^T * y
    leaq    0(%rsi), %r13    # r13 = A row ptr
    xorl    %eax, %eax       # r = 0
    cmpq    %rdi, %rax
    je      .L2_done

.L2_row:
    movsd   0(%rbx,%rax,8), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vbroadcastsd %xmm7, %ymm7

    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L2_vec_done
    movq    %r13, %r10
    movq    %r11, %r11       # r11 = x (already)

.L2_iv:
    vmovupd   0(%r10), %ymm2
    vmovupd   0(%r11), %ymm3
    vmulpd    %ymm2, %ymm7, %ymm2
    vaddpd    %ymm2, %ymm3, %ymm3
    vmovupd   %ymm3, 0(%r11)
    addq    $32, %r10
    addq    $32, %r11
    decq    %r14
    jnz     .L2_iv

.L2_vec_done:
    movq    %r15, %r14
.L2_sl:
    cmpq    %r14, %rdi
    jge     .L2_sd
    movsd   0(%r13,%r14,8), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3
    movsd   0(%r11,%r14,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, 0(%r11,%r14,8)
    incq    %r14
    jmp     .L2_sl

.L2_sd:
    addq    %rdi, %r13
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2_row
.L2_done:

    # STEP 3: x += z
    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L3_vec_done
    movq    %r11, %r10       # r10 = x
    movq    %r12, %r13       # r13 = z

.L3_iv:
    vmovupd   0(%r10), %ymm2
    vmovupd   0(%r13), %ymm3
    vaddpd    %ymm2, %ymm3, %ymm3
    vmovupd   %ymm3, 0(%r10)
    addq    $32, %r10
    addq    $32, %r13
    decq    %r14
    jnz     .L3_iv

.L3_vec_done:
    movq    %r15, %r14
.L3_sl:
    cmpq    %r14, %rdi
    jge     .L3_sd
    movsd   0(%r11,%r14,8), %xmm2
    movsd   0(%r12,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, 0(%r11,%r14,8)
    incq    %r14
    jmp     .L3_sl

.L3_sd:
    # STEP 4: w += alpha * A * x
    leaq    0(%rsi), %r13    # r13 = A row ptr
    xorl    %eax, %eax       # i = 0
    cmpq    %rdi, %rax
    je      .L4_done

.L4_row:
    # Dot product of A row with x
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L4_vec_done
    movq    %r13, %r10       # r10 = A row
    movq    %r11, %r12       # r12 = x (temp)

.L4_iv:
    vmovupd   0(%r10), %ymm3
    vmovupd   0(%r12), %ymm4
    vmulpd    %ymm3, %ymm4, %ymm3
    vaddpd    %ymm2, %ymm3, %ymm2
    addq    $32, %r10
    addq    $32, %r12
    decq    %r14
    jnz     .L4_iv

.L4_vec_done:
    # Scalar tail for dot product
    movq    %r15, %r14
.L4_sl:
    cmpq    %r14, %rdi
    jge     .L4_sd
    movsd   0(%r13,%r14,8), %xmm3
    movsd   0(%r11,%r14,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    incq    %r14
    jmp     .L4_sl

.L4_sd:
    # Reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %ymm3
    vaddpd    %ymm2, %ymm3, %ymm2
    vshufpd   $1, %xmm2, %xmm2, %xmm3
    vaddpd    %xmm2, %xmm3, %xmm2
    # xmm2 lower = dot product

    movsd   0(%r10,%rax,8), %xmm3   # w[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, 0(%r10,%rax,8)

    addq    %rdi, %r13
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4_row
.L4_done:

    addq    $56, %rsp
    vzeroupper
    ret
