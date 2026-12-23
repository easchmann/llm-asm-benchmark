.globl gemver

.text
gemver:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $152, %rsp

    # Save Arguments to Stack
    movq    %rdi, -40(%rbp)      # n
    vmovsd  %xmm0, -48(%rbp)     # alpha
    vmovsd  %xmm1, -56(%rbp)     # beta
    movq    %rsi, -64(%rbp)      # A base
    movq    %rdx, -72(%rbp)      # u1
    movq    %rcx, -80(%rbp)      # v1
    movq    %r8, -88(%rbp)       # u2
    movq    %r9, -96(%rbp)       # v2
    
    # Stack Args
    movq    16(%rbp), %rax
    movq    %rax, -104(%rbp)     # w
    movq    24(%rbp), %rax
    movq    %rax, -112(%rbp)     # x
    movq    32(%rbp), %rax
    movq    %rax, -120(%rbp)     # y
    movq    40(%rbp), %rax
    movq    %rax, -128(%rbp)     # z

    # ------------------------------------------------------------------
    # Loop 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    movq    -40(%rbp), %r12      # r12 = i_cnt (n)
    movq    -64(%rbp), %rsi      # rsi = A_ptr
    
.L_loop1:
    testq   %r12, %r12
    jz      .L_loop1_done

    # Load u1[i], u2[i]
    movq    -72(%rbp), %rcx
    vmovsd  (%rcx), %xmm6
    vunpcklpd %xmm6, %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6   # ymm6 = 4x u1[i]

    movq    -88(%rbp), %rcx
    vmovsd  (%rcx), %xmm7
    vunpcklpd %xmm7, %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7   # ymm7 = 4x u2[i]

    # Inner loop setup
    movq    -40(%rbp), %r13      # j_cnt = n
    movq    -80(%rbp), %r8       # v1_ptr
    movq    -96(%rbp), %r9       # v2_ptr
    xorq    %rdi, %rdi           # offset

.L_loop1_inner:
    cmpq    $4, %r13
    jb      .L_loop1_tail

    vmovupd (%rsi, %rdi, 8), %ymm2
    vbroadcastsd (%r8, %rdi, 8), %ymm3
    vbroadcastsd (%r9, %rdi, 8), %ymm4
    
    vmulpd  %ymm3, %ymm6, %ymm3
    vfmadd231pd %ymm4, %ymm7, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rdi, 8)

    addq    $4, %rdi
    subq    $4, %r13
    jmp     .L_loop1_inner

.L_loop1_tail:
    testq   %r13, %r13
    jz      .L_loop1_inner_done

    vmovsd  (%rsi, %rdi, 8), %xmm2
    vmovsd  (%r8, %rdi, 8), %xmm3
    vmovsd  (%r9, %rdi, 8), %xmm4

    vmulsd  %xmm3, %xmm6, %xmm3
    vfmadd231sd %xmm4, %xmm7, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %rdi, 8)

    addq    $1, %rdi
    subq    $1, %r13
    jmp     .L_loop1_tail

.L_loop1_inner_done:
    addq    $8, -72(%rbp)        # u1++
    addq    $8, -88(%rbp)        # u2++

    movq    -40(%rbp), %rax
    shl     $3, %rax
    addq    %rax, %rsi           # A += n

    decq    %r12
    jmp     .L_loop1

.L_loop1_done:

    # ------------------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j(A[j][i] * y[j])
    # ------------------------------------------------------------------
    
    movq    -40(%rbp), %r12      # i_cnt = n
    xorq    %r11, %r11           # x offset index
    
    vmovsd  -56(%rbp), %xmm15    # beta

.L_loop2:
    testq   %r12, %r12
    jz      .L_loop2_done

    # Accumulator
    vxorpd  %ymm5, %ymm5, %ymm5  # sum_vec (4)
    vxorpd  %xmm6, %xmm6, %xmm6  # sum_scalar

    movq    -40(%rbp), %r13      # j_cnt = n
    movq    -64(%rbp), %rsi      # A_base
    movq    -120(%rbp), %rcx     # y_base
    
    xorq    %rdi, %rdi           # j offset
    
    movq    %r11, %rax           # offset for column access: i_val
    # A[j][i] is at address: A + (j*n + i) = A + j*n*8 + i*8
    
    # Inner loop
.L_loop2_inner:
    cmpq    $4, %r13
    jb      .L_loop2_tail

    # Load A[j][i], A[j+1][i]...
    # This is strided access. Vector gather or scalar is better.
    # Since we can't use AVX2 gather efficiently without checking (and it's slow),
    # let's just do scalar add or construct vector manually? 
    # Requirements say "must be correct". Performance is secondary, but scalar is fine.
    # Actually, strided load: let's use scalar loop for inner j to be safe and fast enough.
    
    vmovsd  (%rcx, %rdi, 8), %ymm0 # y[j]
    
    # A access: A_base + j * (n*8) + i_val
    # need to calculate address.
    movq    -40(%rbp), %rax
    shl     $3, %rax             # n * 8
    imulq   %rdi, %rax           # j * n * 8
    addq    %r11, %rax           # + i_val
    vmovsd  (%rsi, %rax), %ymm1  # A[j][i]
    
    vmulsd  %ymm0, %ymm1, %ymm2
    vaddsd  %ymm2, %ymm6, %ymm6
    
    incq    %rdi
    decq    %r13
    jmp     .L_loop2_inner

.L_loop2_tail:
    testq   %r13, %r13
    jz      .L_loop2_inner_done
    
    vmovsd  (%rcx, %rdi, 8), %ymm0
    
    movq    -40(%rbp), %rax
    shl     $3, %rax
    imulq   %rdi, %rax
    addq    %r11, %rax
    vmovsd  (%rsi, %rax), %ymm1
    
    vmulsd  %ymm0, %ymm1, %ymm2
    vaddsd  %ymm2, %ymm6, %ymm6
    
    incq    %rdi
    decq    %r13
    jmp     .L_loop2_tail

.L_loop2_inner_done:
    # x[i] += beta * sum
    vmulsd  %ymm6, %xmm15, %ymm6
    
    movq    -112(%rbp), %rcx     # x base
    addq    %r11, %rcx
    vaddsd  (%rcx), %ymm6, %ymm6
    vmovsd  %ymm6, (%rcx)

    addq    $8, %r11             # x index advance
    decq    %r12
    jmp     .L_loop2

.L_loop2_done:

    # ------------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ------------------------------------------------------------------
    movq    -40(%rbp), %r12      # cnt
    xorq    %rdi, %rdi
    
.L_loop3:
    testq   %r12, %r12
    jz      .L_loop3_done
    
    cmpq    $4, %r12
    jb      .L_loop3_tail
    
    movq    -112(%rbp), %rcx     # x
    movq    -128(%rbp), %rdx     # z
    vmovupd (%rcx, %rdi), %ymm0
    vmovupd (%rdx, %rdi), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx, %rdi)
    
    addq    $32, %rdi
    subq    $4, %r12
    jmp     .L_loop3

.L_loop3_tail:
    movq    -112(%rbp), %rcx     # x
    movq    -128(%rbp), %rdx     # z
    vmovsd  (%rcx, %rdi), %xmm0
    vmovsd  (%rdx, %rdi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %rdi)
    
    addq    $8, %rdi
    decq    %r12
    jmp     .L_loop3

.L_loop3_done:

    # ------------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j(A[i][j] * x[j])
    # ------------------------------------------------------------------
    movq    -40(%rbp), %r12      # cnt
    xorq    %r11, %r11           # offset
    
    vmovsd  -48(%rbp), %xmm15    # alpha

.L_loop4:
    testq   %r12, %r12
    jz      .L_loop4_done

    # Accumulator
    vxorpd  %ymm6, %ymm6, %ymm6  # sum_vec
    vxorpd  %xmm7, %xmm7, %xmm7  # sum_scalar

    movq    -40(%rbp), %r13      # j_cnt
    movq    -64(%rbp), %rsi      # A_base
    movq    -112(%rbp), %rcx     # x_base
    
    movq    %r11, %rdi           # row offset start
    
    # Inner loop
.L_loop4_inner:
    cmpq    $4, %r13
    jb      .L_loop4_tail

    vmovupd (%rsi, %rdi), %ymm0  # A[i][j..j+3]
    vmovupd (%rcx), %ymm1        # x[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    
    addq    $32, %rdi
    addq    $32, %rcx
    subq    $4, %r13
    jmp     .L_loop4_inner

.L_loop4_tail:
    testq   %r13, %r13
    jz      .L_loop4_inner_done
    
    vmovsd  (%rsi, %rdi), %xmm0
    movq    -112(%rbp), %rcx
    movq    %rdi, %rax
    subq    %r11, %rax           # j index
    vmovsd  (%rcx, %rax), %xmm1  # x[j]
    
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    
    addq    $8, %rdi
    decq    %r13
    jmp     .L_loop4_tail

.L_loop4_inner_done:
    # Reduce YMM6 to XMM7
    vextractf128 $1, %ymm6, %xmm1
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7

    # w[i] += alpha * sum
    vmulsd  %xmm7, %xmm15, %xmm7
    
    movq    -104(%rbp), %rcx     # w base
    addq    %r11, %rcx
    vaddsd  (%rcx), %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx)

    addq    $8, %r11
    decq    %r12
    jmp     .L_loop4

.L_loop4_done:
    # Epilogue
    addq    $152, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
