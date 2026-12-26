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
    movq %r9, %r10           # v2 (caller-saved, safe after phase 1)

    movsd %xmm0, -8(%rbp)    # alpha
    movsd %xmm1, -16(%rbp)   # beta

    # Load remaining pointers from stack
    movq 16(%rbp), %rax
    movq %rax, -24(%rbp)     # w
    movq 24(%rbp), %rax
    movq %rax, -32(%rbp)     # x
    movq 32(%rbp), %rax
    movq %rax, -40(%rbp)     # y
    movq 40(%rbp), %rax
    movq %rax, -48(%rbp)     # z

    # Phase 1: update A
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

    # inner loop over j
    xorl %esi, %esi          # j = 0
.L1_inner:
    cmpq %r12, %rsi
    jge .L1_inner_done

    # vector if j+4 <= n
    leaq 4(%rsi), %r8
    cmpq %r12, %r8
    jg .L1_scalar

    # v1[j] * u1[i]
    vmovupd (%r15,%rsi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    # v2[j] * u2[i]
    vmovupd (%r10,%rsi,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    # A[i,j] + term
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd (%rcx,%rsi,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .L1_inner

.L1_scalar:
    cmpq %r12, %rsi
    jge .L1_inner_done
    vmovsd (%rcx,%rsi,8), %xmm0
    vmovsd (%r15,%rsi,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1   # u1[i]*v1[j]
    vmovsd (%r10,%rsi,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4   # u2[i]*v2[j]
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
    vmovsd -16(%rbp), %xmm0        # beta
    movq -40(%rbp), %rax           # y
    vmovsd (%rax,%rdi,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1     # t
    vbroadcastsd %xmm1, %ymm4      # t in all lanes

    # rowA = A + j*n
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %rcx         # &A[j][0]

    movq -32(%rbp), %rdx           # x pointer
    xorl %esi, %esi                # i = 0
.L2_inner:
    cmpq %r12, %rsi
    jge .L2_inner_done
    leaq 4(%rsi), %r8
    cmpq %r12, %r8
    jg .L2_scalar

    # x[i..i+3] += A[j][i..i+3] * t
    vmovupd (%rcx,%rsi,8), %ymm0   # A
    vmovupd (%rdx,%rsi,8), %ymm1   # x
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
    vmulsd %xmm4, %xmm0, %xmm0     # t * A
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rsi,8)
    incq %rsi
    jmp .L2_scalar

.L2_inner_done:
    incq %rdi
    jmp .L2_outer
.L2_done:

    # Phase 3: x[i] += z[i]
    movq -32(%rbp), %rdx           # x
    movq -48(%rbp), %rax           # z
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

    movq -32(%rbp), %rdx           # x
    movq -24(%rbp), %r8            # w

    # accumulators: vector (ymm4) and scalar (xmm5)
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %xmm5, %xmm5, %xmm5

    xorl %esi, %esi                # j = 0
.L4_inner:
    cmpq %r12, %rsi
    jge .L4_inner_done
    leaq 4(%rsi), %r9
    cmpq %r12, %r9
    jg .L4_tail

    # vector accumulate A[i][j..j+3] * x[j..j+3]
    vmovupd (%rcx,%rsi,8), %ymm0   # A
    vmovupd (%rdx,%rsi,8), %ymm1   # x
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm4, %ymm4
    addq $4, %rsi
    jmp .L4_inner

.L4_tail:
    cmpq %r12, %rsi
    jge .L4_inner_done
    vmovsd (%rcx,%rsi,8), %xmm0    # A
    vmovsd (%rdx,%rsi,8), %xmm1    # x
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5
    incq %rsi
    jmp .L4_tail

.L4_inner_done:
    # Reduce vector accumulator ymm4 to scalar in xmm0
    vextractf128 $1, %ymm4, %xmm1  # upper 128
    vaddpd %xmm1, %xmm4, %xmm0     # low+high pairs
    vhaddpd %xmm0, %xmm0, %xmm0    # [a0+a1, a2+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # high double in low lane
    vaddsd %xmm1, %xmm0, %xmm0     # total sum

    # Add scalar accumulator
    vaddsd %xmm5, %xmm0, %xmm0

    # t = alpha * sum
    vmovsd -8(%rbp), %xmm1         # alpha
    vmulsd %xmm1, %xmm0, %xmm0     # t

    # w[i] += t
    vmovsd (%r8,%rdi,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%rdi,8)

    incq %rdi
    jmp .L4_outer
.L4_done:

    # Epilogue - restore callee-saved and return
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
