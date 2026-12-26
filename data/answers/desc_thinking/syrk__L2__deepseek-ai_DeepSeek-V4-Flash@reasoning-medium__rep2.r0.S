.section .text
.globl syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to persistent registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m
    movq %rdx, %r14          # r14 = C
    movq %rcx, %r15          # r15 = A
    vmovsd %xmm0, %xmm6      # xmm6 = alpha
    vmovsd %xmm1, %xmm7      # xmm7 = beta

    # i = 0
    xorl %ebx, %ebx          # rbx = i

.Li_loop:
    # if i >= n, exit
    cmpq %r12, %rbx
    jge .Lend

    # Compute row_i_ptr = A + i*m*8
    movq %rbx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax          # rax = A + i*m*8
    movq %rax, %r9           # r9 = row_i_ptr

    # Compute C_i_ptr = C + i*n*8
    movq %rbx, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r14, %rax          # rax = C + i*n*8
    movq %rax, %r10          # r10 = C_i_ptr

    # j = 0
    xorl %ebp, %ebp          # rbp = j

.Lj_loop:
    # if j > i, exit j loop
    cmpq %rbx, %rbp
    ja .Ldone_j

    # Compute row_j_ptr = A + j*m*8
    movq %rbp, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax          # rax = A + j*m*8
    movq %rax, %r11          # r11 = row_j_ptr

    # Dot product: sum = row_i · row_j
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0  (4 partial sums)

    # k = 0
    xorl %r8d, %r8d          # r8 = k

    # Main loop while k+4 <= m
    movq %r13, %rsi
    subq $4, %rsi            # rsi = m - 4
    cmpq %rsi, %r8
    jg .Ltail_dot            # if m < 4, skip

.Ldot_main:
    # offset = k*8
    movq %r8, %rcx
    shlq $3, %rcx

    vmovupd (%r9,%rcx), %ymm1   # load 4 doubles from row_i
    vmovupd (%r11,%rcx), %ymm2  # load 4 doubles from row_j
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0  # ymm0 += ymm1 * ymm2

    addq $4, %r8
    cmpq %rsi, %r8
    jle .Ldot_main

.Ltail_dot:
    # Reduce the 4 partial sums in ymm0 to one scalar in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum

    # Tail loop for remaining k (k < m)
    cmpq %r13, %r8
    jge .Ldone_dot

.Ltail_loop:
    movq %r8, %rcx
    shlq $3, %rcx
    vmovsd (%r9,%rcx), %xmm1
    vmovsd (%r11,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0      # xmm0 += xmm1 * xmm2

    incq %r8
    cmpq %r13, %r8
    jl .Ltail_loop

.Ldone_dot:
    # Compute alpha*sum + beta*C[i,j]
    # j offset
    movq %rbp, %rcx
    shlq $3, %rcx

    vmulsd %xmm6, %xmm0, %xmm1      # xmm1 = alpha * sum
    vmovsd (%r10,%rcx), %xmm2       # xmm2 = C[i,j]
    vmulsd %xmm7, %xmm2, %xmm2      # xmm2 = beta * C[i,j]
    vaddsd %xmm2, %xmm1, %xmm1      # xmm1 = alpha*sum + beta*C
    vmovsd %xmm1, (%r10,%rcx)       # store result

    # j++
    incq %rbp
    jmp .Lj_loop

.Ldone_j:
    # i++
    incq %rbx
    jmp .Li_loop

.Lend:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    # Clear upper ymm bits to avoid AVX-SSE transition penalty
    vzeroupper

    ret

.size syrk, .-syrk
