.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp            # local storage: 4 pointers + alignment

    # Move arguments to safe places
    movq %rdi, %rbx           # n
    movq %rsi, %rbp           # A
    movq %rdx, %r12           # u1
    movq %rcx, %r13           # v1
    movq %r8,  %r14           # u2
    movq %r9,  %r15           # v2

    # Stack arguments (w, x, y, z) after pushes and sub
    # entry: [rsp] = return address
    # after 6 pushes: rsp = original-48
    # then sub 48: rsp = original-96
    # original stack args at original+8, +16, +24, +32
    # now at rsp+104, +112, +120, +128
    movq 104(%rsp), %rax
    movq %rax, 0(%rsp)
    movq 112(%rsp), %rax
    movq %rax, 8(%rsp)
    movq 120(%rsp), %rax
    movq %rax, 16(%rsp)
    movq 128(%rsp), %rax
    movq %rax, 24(%rsp)

    # Broadcast scalar constants
    vmovapd %xmm0, %xmm14     # alpha
    vmovapd %xmm1, %xmm15     # beta

    # ------------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq %r8, %r8             # i = 0
    movq %rbx, %r9
    shlq $3, %r9              # row stride = n*8
    movq %rbp, %r10           # current row pointer

.Lloop1_i:
    cmpq %rbx, %r8
    jge .Lloop1_done

    # load u1[i], u2[i]
    movsd (%r12,%r8,8), %xmm0
    movsd (%r14,%r8,8), %xmm1
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorq %r11, %r11           # j = 0
    movq %r13, %rax           # v1 pointer
    movq %r15, %rcx           # v2 pointer
    movq %r10, %rdx           # A[i]

.Lloop1_j:
    movq %rbx, %rsi
    subq %r11, %rsi
    cmpq $4, %rsi
    jl .Lloop1_remainder

    vmovupd (%rax), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd (%rdx), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx)

    addq $32, %rax
    addq $32, %rcx
    addq $32, %rdx
    addq $4, %r11
    jmp .Lloop1_j

.Lloop1_remainder:
    cmpq %rbx, %r11
    jge .Lloop1_next_i

    movsd (%rax), %xmm4
    movsd (%rcx), %xmm5
    vfmadd231sd %xmm2, %xmm4, %xmm5
    movsd (%rdx), %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    movsd %xmm5, (%rdx)

    addq $8, %rax
    addq $8, %rcx
    addq $8, %rdx
    incq %r11
    jmp .Lloop1_remainder

.Lloop1_next_i:
    addq %r9, %r10            # next row
    incq %r8
    jmp .Lloop1_i

.Lloop1_done:

    # ------------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ------------------------------------------------------------
    movq 8(%rsp), %r10        # x pointer
    xorq %r8, %r8             # i = 0
.Lloop2_i:
    cmpq %rbx, %r8
    jge .Lloop2_done

    vxorpd %xmm0, %xmm0, %xmm0   # sum scalar
    xorq %r11, %r11           # j = 0

.Lloop2_j:
    cmpq %rbx, %r11
    jge .Lloop2_next

    # scalar sum += A[j*n+i] * y[j]
    movq %r11, %rcx
    imulq %rbx, %rcx
    addq %r8, %rcx
    movsd (%rbp,%rcx,8), %xmm1
    movq 16(%rsp), %rax
    movsd (%rax,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Lloop2_j

.Lloop2_next:
    # x[i] += beta * sum
    vmovsd (%r10,%r8,8), %xmm1
    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r8,8)

    incq %r8
    jmp .Lloop2_i

.Lloop2_done:

    # ------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ------------------------------------------------------------
    movq 8(%rsp), %r10        # x
    movq 24(%rsp), %r11       # z
    xorq %r8, %r8
.Lloop3:
    cmpq %rbx, %r8
    jge .Lloop3_done

    movq %rbx, %rsi
    subq %r8, %rsi
    cmpq $4, %rsi
    jl .Lloop3_scalar

    vmovupd (%r10,%r8,8), %ymm0
    vmovupd (%r11,%r8,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r8,8)
    addq $4, %r8
    jmp .Lloop3

.Lloop3_scalar:
    cmpq %rbx, %r8
    jge .Lloop3_done
    movsd (%r10,%r8,8), %xmm0
    movsd (%r11,%r8,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r10,%r8,8)
    incq %r8
    jmp .Lloop3_scalar

.Lloop3_done:

    # ------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ------------------------------------------------------------
    movq 0(%rsp), %r10        # w pointer
    xorq %r8, %r8             # i = 0
.Lloop4_i:
    cmpq %rbx, %r8
    jge .Lloop4_done

    # row pointer = A + i*n*8
    movq %rbp, %rax
    movq %r8, %rcx
    imulq %rbx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax           # A[i]

    movq 8(%rsp), %rdx        # x pointer

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r11, %r11           # j = 0

.Lloop4_j:
    movq %rbx, %rsi
    subq %r11, %rsi
    cmpq $4, %rsi
    jl .Lloop4_remainder

    vmovupd (%rax,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    jmp .Lloop4_j

.Lloop4_remainder:
    cmpq %rbx, %r11
    jge .Lloop4_next

    movsd (%rax,%r11,8), %xmm1
    movsd (%rdx,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Lloop4_remainder

.Lloop4_next:
    # horizontal add ymm0 (4 doubles) -> xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # w[i] += alpha * sum
    vmovsd (%r10,%r8,8), %xmm1
    vmulsd %xmm14, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r8,8)

    incq %r8
    jmp .Lloop4_i

.Lloop4_done:

    # restore callee-saved
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
