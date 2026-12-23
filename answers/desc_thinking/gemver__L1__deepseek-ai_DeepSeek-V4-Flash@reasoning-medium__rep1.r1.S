.text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Load arguments into persistent registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # u1
    movq %rcx, %r15          # v1
    movq %r8, %rbx           # u2
    movq %r9, %r10           # v2

    # Store alpha and beta in safe local slots
    movsd %xmm0, -48(%rbp)   # alpha
    movsd %xmm1, -56(%rbp)   # beta

    # Load stack arguments
    movq 16(%rbp), %rax
    movq %rax, -64(%rbp)     # w
    movq 24(%rbp), %rax
    movq %rax, -72(%rbp)     # x
    movq 32(%rbp), %rax
    movq %rax, -80(%rbp)     # y
    movq 40(%rbp), %rax
    movq %rax, -88(%rbp)     # z

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl %edi, %edi          # i = 0
.L1_outer:
    cmpq %r12, %rdi
    jge .L1_done

    # rowA = A + i*n
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %rcx   # &A[i*n]

    # broadcast u1[i] and u2[i]
    vmovsd (%r14,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2 # u1[i]
    vmovsd (%rbx,%rdi,8), %xmm3
    vbroadcastsd %xmm3, %ymm3 # u2[i]

    xorl %esi, %esi          # j = 0
.L1_inner:
    cmpq %r12, %rsi
    jge .L1_inner_done

    leaq 4(%rsi), %r8
    cmpq %r12, %r8
    jg .L1_scalar

    vmovupd (%r15,%rsi,8), %ymm4   # v1[j]
    vmulpd %ymm2, %ymm4, %ymm4     # u1[i]*v1[j]
    vmovupd (%r10,%rsi,8), %ymm5   # v2[j]
    vmulpd %ymm3, %ymm5, %ymm5     # u2[i]*v2[j]
    vaddpd %ymm5, %ymm4, %ymm4     # u1[i]*v1[j] + u2[i]*v2[j]
    vmovupd (%rcx,%rsi,8), %ymm5   # A[i][j]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .L1_inner

.L1_scalar:
    cmpq %r12, %rsi
    jge .L1_inner_done
    vmovsd (%rcx,%rsi,8), %xmm0
    vmovsd (%r15,%rsi,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd (%r10,%rsi,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rsi,8)
    incq %rsi
    jmp .L1_scalar

.L1_inner_done:
    incq %rdi
    jmp .L1_outer
.L1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    xorl %edi, %edi          # j = 0
.L2_outer:
    cmpq %r12, %rdi
    jge .L2_done

    # t = beta * y[j]
    vmovsd -56(%rbp), %xmm0        # beta
    movq -80(%rbp), %rax           # y
    vmovsd (%rax,%rdi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm4      # t in all lanes

    # rowA = A + j*n
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %rcx         # &A[j][0]

    movq -72(%rbp), %rdx           # x pointer
    xorl %esi, %esi                # i = 0
.L2_inner:
    cmpq %r12, %rsi
    jge .L2_inner_done
    leaq 4(%rsi), %r8
    cmpq %r12, %r8
    jg .L2_scalar

    vmovupd (%rcx,%rsi,8), %ymm0   # A[j][i]
    vmovupd (%rdx,%rsi,8), %ymm1   # x[i]
    vmulpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rsi,8)
    addq $4, %rsi
    jmp .L2_inner

.L2_scalar:
    cmpq %r12, %rsi
    jge .L2_inner_done
    vmovsd (%rcx,%rsi,8), %xmm0
    vmovsd (%rdx,%rsi,8), %xmm1
    vmulsd %xmm4, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rsi,8)
    incq %rsi
    jmp .L2_scalar

.L2_inner_done:
    incq %rdi
    jmp .L2_outer
.L2_done:

    # Phase 3: x[i] += z[i]
    movq -72(%rbp), %rdx           # x
    movq -88(%rbp), %rax           # z
    xorl %esi, %esi
.L3:
    cmpq %r12, %rsi
    jge .L3_done
    vmovsd (%rdx,%rsi,8), %xmm0
    vaddsd (%rax,%rsi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rsi,8)
    incq %rsi
    jmp .L3
.L3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    xorl %edi, %edi                # i = 0
.L4_outer:
    cmpq %r12, %rdi
    jge .L4_done

    # rowA = A + i*n
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %rcx         # &A[i][0]

    movq -72(%rbp), %rdx           # x
    movq -64(%rbp), %r8            # w

    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %xmm5, %xmm5, %xmm5

    xorl %esi, %esi                # j = 0
.L4_inner:
    cmpq %r12, %rsi
    jge .L4_inner_done
    leaq 4(%rsi), %r9
    cmpq %r12, %r9
    jg .L4_tail

    vmovupd (%rcx,%rsi,8), %ymm0   # A[i][j]
    vmovupd (%rdx,%rsi,8), %ymm1   # x[j]
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm4, %ymm4
    addq $4, %rsi
    jmp .L4_inner

.L4_tail:
    cmpq %r12, %rsi
    jge .L4_inner_done
    vmovsd (%rcx,%rsi,8), %xmm0
    vmovsd (%rdx,%rsi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5
    incq %rsi
    jmp .L4_tail

.L4_inner_done:
    # Reduce 256-bit vector accumulator to scalar
    vextractf128 $1, %ymm4, %xmm1
    vaddpd %xmm1, %xmm4, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm5, %xmm0, %xmm0     # add scalar tail sum

    # w[i] += alpha * sum
    vmovsd -48(%rbp), %xmm1        # alpha
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%rdi,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%rdi,8)

    incq %rdi
    jmp .L4_outer
.L4_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
