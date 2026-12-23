.section .text
.globl syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (base pointer)
    # rcx = A (base pointer)

    # Save n and m in callee-saved registers
    movq %rdi, %r10        # r10 = n
    movq %rsi, %r11        # r11 = m

    # Outer loop: i = 0 .. n-1
    xorl %ebx, %ebx        # rbx = i = 0
    testq %r10, %r10
    jz .Ldone             # if n == 0, skip entirely (shouldn't happen but safe)

.Louter_loop:
    # Compute pointers for row i:
    # r13 = C + i*n*8
    movq %r10, %rax        # rax = n
    imulq %rbx, %rax       # rax = i*n
    shlq $3, %rax          # rax = i*n*8
    leaq (%rdx, %rax), %r13 # r13 = C + i*n*8

    # r14 = A + i*m*8
    movq %r11, %rax        # rax = m
    imulq %rbx, %rax       # rax = i*m
    shlq $3, %rax          # rax = i*m*8
    leaq (%rcx, %rax), %r14 # r14 = A + i*m*8

    # Inner loop: j = 0 .. i (inclusive)
    xorl %r12d, %r12d      # r12 = j = 0

.Linner_loop:
    # Check j <= i
    cmpq %rbx, %r12
    ja .Lnext_row          # if j > i, skip (should not happen because loop bound)

    # r15 = C[i][j] = r13 + j*8
    movq %r12, %rax
    shlq $3, %rax          # j*8
    leaq (%r13, %rax), %r15

    # Compute pointer to A[j] row
    # r8 = A + j*m*8
    movq %r11, %rax
    imulq %r12, %rax       # j*m
    shlq $3, %rax          # j*m*8
    leaq (%rcx, %rax), %r8  # r8 = A + j*m*8

    # Initialize dot product accumulator
    vxorpd %ymm2, %ymm2, %ymm2   # ymm2 = 0.0 (4 doubles)

    # Vector loop over k: 0,4,8,... while k+4 <= m
    xorl %r9d, %r9d        # r9 = k = 0
    movq %r11, %rax
    andq $-4, %rax         # rax = m - (m mod 4) = largest multiple of 4 <= m
    cmpq %rax, %r9
    jge .Lvector_done

.Lvector_loop:
    # Load A[i][k..k+3] into ymm3
    vmovupd (%r14, %r9, 8), %ymm3
    # Load A[j][k..k+3] into ymm4
    vmovupd (%r8, %r9, 8), %ymm4
    # Multiply and accumulate into ymm2
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    addq $4, %r9
    cmpq %rax, %r9
    jl .Lvector_loop

.Lvector_done:
    # Horizontal sum of ymm2 (4 doubles) into xmm2 (scalar)
    vextractf128 $1, %ymm2, %xmm6   # xmm6 = high 128 bits
    vaddpd %xmm6, %xmm2, %xmm7      # xmm7 = low + high
    vpermilpd $0b01, %xmm7, %xmm6   # xmm6 = swapped halves
    vaddsd %xmm6, %xmm7, %xmm2      # xmm2 = sum of 4 doubles

    # Scalar tail: handle remaining k = vector_len .. m-1
.Lscalar_tail:
    cmpq %r11, %r9
    jge .Ltail_done

.Ltail_loop:
    movsd (%r14, %r9, 8), %xmm3
    movsd (%r8, %r9, 8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    incq %r9
    cmpq %r11, %r9
    jl .Ltail_loop

.Ltail_done:
    # Now xmm2 = dot product (scalar)
    # C[i][j] = alpha * dot + beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2      # alpha * dot
    movsd (%r15), %xmm3             # load C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3      # beta * C[i][j]
    vaddsd %xmm3, %xmm2, %xmm2      # alpha*dot + beta*C
    movsd %xmm2, (%r15)             # store back

    # Increment j
    incq %r12
    jmp .Linner_loop

.Lnext_row:
    # Increment i
    incq %rbx
    cmpq %r10, %rbx
    jl .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    vzeroupper
    ret
.size syrk, .-syrk
