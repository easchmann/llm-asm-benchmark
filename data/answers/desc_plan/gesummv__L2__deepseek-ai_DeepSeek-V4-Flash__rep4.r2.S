.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # B
    movq %rcx, %r15          # tmp

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm6   # alpha broadcast (might be useful later)
    vbroadcastsd %xmm1, %ymm7   # beta broadcast

    # Save scalar alpha and beta for remainder
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Outer loop: i in rbx (0 .. n-1)
    xorq %rbx, %rbx          # i = 0

.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # Compute byte offset for row i: (i * n * 8)
    movq %rbx, %rax          # i
    imulq %r12, %rax         # i*n
    shlq $3, %rax            # i*n*8

    # Row pointers:
    # r10 = A + i*n*8
    movq %r13, %r10
    addq %rax, %r10
    # r11 = B + i*n*8
    movq %r14, %r11
    addq %rax, %r11
    # rcx = tmp + i*8
    movq %r15, %rcx
    movq %rbx, %rdx
    shlq $3, %rdx
    addq %rdx, %rcx

    # ---- Compute tmp[i] = sum_j A[i][j]*x[j] ----
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorq %rdx, %rdx          # j = 0
    # vector limit = n - (n%4)
    movq %r12, %rax
    andq $-4, %rax           # round down to multiple of 4

.Lvector_tmp:
    cmpq %rax, %rdx
    jge .Lscalar_tmp_start
    vmovupd (%r10,%rdx,8), %ymm1   # A row, 4 doubles
    vmovupd (%r8,%rdx,8), %ymm2    # x, 4 doubles
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $4, %rdx
    jmp .Lvector_tmp

.Lscalar_tmp_start:
    # Horizontal reduction of ymm0 -> xmm10 (scalar sum)
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %xmm0, %xmm10

    # Scalar remainder (0..3 elements)
    cmpq %r12, %rdx
    jge .Lstore_tmp
.Lscalar_tmp_loop:
    vmovsd (%r10,%rdx,8), %xmm11
    vmovsd (%r8,%rdx,8), %xmm12
    vmulsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    incq %rdx
    cmpq %r12, %rdx
    jl .Lscalar_tmp_loop

.Lstore_tmp:
    vmovsd %xmm10, (%rcx)        # tmp[i]

    # ---- Compute y[i] = alpha*tmp[i] + beta * sum_j B[i][j]*x[j] ----
    vxorpd %ymm0, %ymm0, %ymm0   # acc_B = 0
    xorq %rdx, %rdx          # j = 0
    movq %r12, %rax
    andq $-4, %rax           # vector limit

.Lvector_B:
    cmpq %rax, %rdx
    jge .Lscalar_B_start
    vmovupd (%r11,%rdx,8), %ymm1
    vmovupd (%r8,%rdx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $4, %rdx
    jmp .Lvector_B

.Lscalar_B_start:
    # reduce acc_B
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %xmm0, %xmm10

    cmpq %r12, %rdx
    jge .Lcompute_y
.Lscalar_B_loop:
    vmovsd (%r11,%rdx,8), %xmm11
    vmovsd (%r8,%rdx,8), %xmm12
    vmulsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    incq %rdx
    cmpq %r12, %rdx
    jl .Lscalar_B_loop

.Lcompute_y:
    # y[i] = alpha * tmp[i] + beta * scalar_B
    vmovsd (%rcx), %xmm11       # tmp[i]
    vmulsd %xmm8, %xmm11, %xmm11
    vmulsd %xmm9, %xmm10, %xmm10
    vaddsd %xmm10, %xmm11, %xmm11

    # store to y[i]
    movq %r9, %rax
    movq %rbx, %rdx
    shlq $3, %rdx               # i*8
    addq %rdx, %rax
    vmovsd %xmm11, (%rax)

    # next i
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    # restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
