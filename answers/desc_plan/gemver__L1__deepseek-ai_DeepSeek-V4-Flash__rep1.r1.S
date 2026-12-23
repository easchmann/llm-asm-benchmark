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
    subq $40, %rsp            # local storage for w, x, y, z pointers

    # Move arguments to safe places
    movq %rdi, %rbx           # n
    movq %rsi, %rbp           # A
    movq %rdx, %r12           # u1
    movq %rcx, %r13           # v1
    movq %r8,  %r14           # u2
    movq %r9,  %r15           # v2

    # Stack arguments (w, x, y, z) after pushes and sub
    movq 48(%rsp), %rax       # w  (original rsp + 8 + 6*8 + 40?  Actually compute offsets carefully)
    # Let’s recompute stack offset:
    # entry: [rsp] = return address
    # after 6 pushes: rsp = original-48
    # then sub 40: rsp = original-88
    # original stack args at original+8, +16, +24, +32
    # now at rsp+96, +104, +112, +120
    movq 96(%rsp), %rax
    movq %rax, 0(%rsp)
    movq 104(%rsp), %rax
    movq %rax, 8(%rsp)
    movq 112(%rsp), %rax
    movq %rax, 16(%rsp)
    movq 120(%rsp), %rax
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

    vxorpd %ymm0, %ymm0, %ymm0   # sum vector (4 doubles)
    xorq %r11, %r11           # j = 0

.Lloop2_j:
    movq %rbx, %rsi
    subq %r11, %rsi
    cmpq $4, %rsi
    jl .Lloop2_remainder

    # Load y[j..j+3]
    movq 16(%rsp), %rax       # y pointer
    vmovupd (%rax,%r11,8), %ymm1

    # Build 4 indices: j, j+1, j+2, j+3
    # We'll use a small loop construct for the gather to avoid VSIB issues.
    # Instead, we'll do scalar for this inner loop.

    # Fall to scalar for clarity and correctness
    jmp .Lloop2_remainder

.Lloop2_remainder:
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
    jmp .Lloop2_remainder

.Lloop2_next:
    # horizontal add from xmm0 (it's scalar already)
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

    # 4 at a time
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
    # horizontal add ymm0 -> xmm0 (scalar sum)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, %xmm1

    # w[i] += alpha * sum
    vmovsd (%r10,%r8,8), %xmm2
    vfmadd231sd %xmm14, %xmm1, %xmm2
    vmovsd %xmm2, (%r10,%r8,8)

    incq %r8
    jmp .Lloop4_i

.Lloop4_done:

    # restore callee-saved
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
