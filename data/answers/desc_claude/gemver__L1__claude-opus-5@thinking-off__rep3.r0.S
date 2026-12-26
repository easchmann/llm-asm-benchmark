    .text
    .globl gemver
    .type gemver, @function

# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r10          # w
    mov     24(%rbp), %r11          # x
    mov     32(%rbp), %r12          # y
    mov     40(%rbp), %r13          # z

    test    %rdi, %rdi
    jle     .Ldone

    vmovsd  %xmm0, %xmm0, %xmm14    # alpha
    vmovsd  %xmm1, %xmm1, %xmm15    # beta

    mov     %rdi, %rbx              # n
    mov     %rsi, %r14              # A

    #-------------------------------------------------------------------
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #-------------------------------------------------------------------
    xor     %r15, %r15              # i
    mov     %r14, %rax              # &A[i][0]
.LP1_row:
    vbroadcastsd (%rdx,%r15,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r15,8), %ymm3    # u2[i]

    xor     %rsi, %rsi              # j
    mov     %rbx, %rdi
    and     $-4, %rdi               # n4 = n & ~3
    jmp     .LP1_vec_test
.LP1_vec:
    vmovupd (%rcx,%rsi,8), %ymm4        # v1[j..]
    vmovupd (%r9,%rsi,8), %ymm5         # v2[j..]
    vmovupd (%rax,%rsi,8), %ymm6        # A[i][j..]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%rsi,8)
    add     $4, %rsi
.LP1_vec_test:
    cmp     %rdi, %rsi
    jb      .LP1_vec

    jmp     .LP1_tail_test
.LP1_tail:
    vmovsd  (%rcx,%rsi,8), %xmm4
    vmovsd  (%r9,%rsi,8), %xmm5
    vmovsd  (%rax,%rsi,8), %xmm6
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax,%rsi,8)
    add     $1, %rsi
.LP1_tail_test:
    cmp     %rbx, %rsi
    jb      .LP1_tail

    lea     (%rax,%rbx,8), %rax     # next row
    add     $1, %r15
    cmp     %rbx, %r15
    jb      .LP1_row

    #-------------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]   (A^T * y)
    #          then x[i] += z[i]
    # Done as: for each row j, x[0..n-1] += beta*y[j] * A[j][0..n-1]
    #-------------------------------------------------------------------
    xor     %r15, %r15              # j
    mov     %r14, %rax              # &A[j][0]
    mov     %rbx, %rdi
    and     $-4, %rdi               # n4
.LP2_row:
    vmovsd  (%r12,%r15,8), %xmm2    # y[j]
    vmulsd  %xmm15, %xmm2, %xmm2    # beta*y[j]
    vbroadcastsd %xmm2, %ymm2

    xor     %rsi, %rsi
    jmp     .LP2_vec_test
.LP2_vec:
    vmovupd (%rax,%rsi,8), %ymm4        # A[j][i..]
    vmovupd (%r11,%rsi,8), %ymm6        # x[i..]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rsi,8)
    add     $4, %rsi
.LP2_vec_test:
    cmp     %rdi, %rsi
    jb      .LP2_vec

    jmp     .LP2_tail_test
.LP2_tail:
    vmovsd  (%rax,%rsi,8), %xmm4
    vmovsd  (%r11,%rsi,8), %xmm6
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rsi,8)
    add     $1, %rsi
.LP2_tail_test:
    cmp     %rbx, %rsi
    jb      .LP2_tail

    lea     (%rax,%rbx,8), %rax
    add     $1, %r15
    cmp     %rbx, %r15
    jb      .LP2_row

    # x[i] += z[i]
    xor     %rsi, %rsi
    jmp     .LPZ_vec_test
.LPZ_vec:
    vmovupd (%r11,%rsi,8), %ymm0
    vmovupd (%r13,%rsi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    add     $4, %rsi
.LPZ_vec_test:
    cmp     %rdi, %rsi
    jb      .LPZ_vec
    jmp     .LPZ_tail_test
.LPZ_tail:
    vmovsd  (%r11,%rsi,8), %xmm0
    vmovsd  (%r13,%rsi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rsi,8)
    add     $1, %rsi
.LPZ_tail_test:
    cmp     %rbx, %rsi
    jb      .LPZ_tail

    #-------------------------------------------------------------------
    # Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
    #-------------------------------------------------------------------
    xor     %r15, %r15              # i
    mov     %r14, %rax              # &A[i][0]
.LP3_row:
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10

    mov     %rbx, %rdi
    and     $-16, %rdi              # n16
    xor     %rsi, %rsi
    jmp     .LP3_v16_test
.LP3_v16:
    vmovupd (%rax,%rsi,8), %ymm0
    vmovupd 32(%rax,%rsi,8), %ymm1
    vmovupd 64(%rax,%rsi,8), %ymm2
    vmovupd 96(%rax,%rsi,8), %ymm3
    vmulpd  (%r11,%rsi,8), %ymm0, %ymm0
    vmulpd  32(%r11,%rsi,8), %ymm1, %ymm1
    vmulpd  64(%r11,%rsi,8), %ymm2, %ymm2
    vmulpd  96(%r11,%rsi,8), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm2, %ymm9, %ymm9
    vaddpd  %ymm3, %ymm10, %ymm10
    add     $16, %rsi
.LP3_v16_test:
    cmp     %rdi, %rsi
    jb      .LP3_v16

    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7

    mov     %rbx, %rdi
    and     $-4, %rdi
    jmp     .LP3_v4_test
.LP3_v4:
    vmovupd (%rax,%rsi,8), %ymm0
    vmulpd  (%r11,%rsi,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm7, %ymm7
    add     $4, %rsi
.LP3_v4_test:
    cmp     %rdi, %rsi
    jb      .LP3_v4

    # horizontal sum of ymm7
    vextractf128 $1, %ymm7, %xmm0
    vaddpd  %xmm0, %xmm7, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7

    jmp     .LP3_tail_test
.LP3_tail:
    vmovsd  (%rax,%rsi,8), %xmm0
    vmulsd  (%r11,%rsi,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    add     $1, %rsi
.LP3_tail_test:
    cmp     %rbx, %rsi
    jb      .LP3_tail

    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  (%r10,%r15,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%r10,%r15,8)

    lea     (%rax,%rbx,8), %rax
    add     $1, %r15
    cmp     %rbx, %r15
    jb      .LP3_row

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
