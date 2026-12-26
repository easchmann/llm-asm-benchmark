.section .text
.globl trmm
.type trmm, @function
trmm:
    pushq %rbx
    pushq %r12

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    vbroadcastsd %xmm0, %ymm0           # ymm0 = [alpha, alpha, alpha, alpha]

    # r12 = n & -4 (multiple of 4 columns)
    movq %rsi, %r12
    andq $-4, %r12

    # r8 = pointer to row i of B (starts at B for i=0)
    movq %rcx, %r8

    # i = 0
    xorq %r9, %r9

.L_outer_i:
    cmpq %rdi, %r9
    jge .L_done

    # k = i+1
    movq %r9, %r11
    incq %r11

    # Initialize A[k][i] pointer for k = i+1
    leaq (%rdx, %r9, 8), %rax           # rax = A + 8*i
    movq %r11, %r10
    imulq %rdi, %r10                    # r10 = k*m
    leaq (%rax, %r10, 8), %rax          # rax = A + 8*(i + k*m)

    # Initialize row k pointer (r10) for k = i+1
    leaq (%r8, %rsi, 8), %r10           # r10 = B + 8*n*(i+1)

.L_inner_k:
    cmpq %rdi, %r11
    jge .L_end_inner_k

    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # Vector loop over j (4 doubles per iteration)
    xorq %rbx, %rbx
.L_vector_j:
    cmpq %r12, %rbx
    jge .L_scalar_j

    vmovupd (%r8, %rbx, 8), %ymm4       # load B[i][j:j+4]
    vmovupd (%r10, %rbx, 8), %ymm3      # load B[k][j:j+4]
    vmulpd %ymm2, %ymm3, %ymm3          # ymm3 *= A[k][i]
    vaddpd %ymm3, %ymm4, %ymm4          # ymm4 += ymm3
    vmovupd %ymm4, (%r8, %rbx, 8)       # store B[i][j:j+4]

    addq $4, %rbx
    jmp .L_vector_j

.L_scalar_j:
    # Scalar loop over remaining columns
    movq %r12, %rbx
.L_scalar_loop:
    cmpq %rsi, %rbx
    jge .L_end_scalar_j

    vmovsd (%r8, %rbx, 8), %xmm3        # load B[i][j]
    vmovsd (%r10, %rbx, 8), %xmm4       # load B[k][j]
    vmulsd %xmm2, %xmm4, %xmm4          # xmm4 *= A[k][i]
    vaddsd %xmm4, %xmm3, %xmm3          # xmm3 += xmm4
    vmovsd %xmm3, (%r8, %rbx, 8)        # store B[i][j]

    incq %rbx
    jmp .L_scalar_loop

.L_end_scalar_j:
    # Advance to next k
    incq %r11
    leaq (%rax, %rdi, 8), %rax          # rax += 8*m
    leaq (%r10, %rsi, 8), %r10          # r10 += 8*n
    jmp .L_inner_k

.L_end_inner_k:
    # Scale row i by alpha
    xorq %rbx, %rbx
.L_scale_vector:
    cmpq %r12, %rbx
    jge .L_scale_scalar

    vmovupd (%r8, %rbx, 8), %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rbx, 8)

    addq $4, %rbx
    jmp .L_scale_vector

.L_scale_scalar:
    movq %r12, %rbx
.L_scale_scalar_loop:
    cmpq %rsi, %rbx
    jge .L_end_scale

    vmovsd (%r8, %rbx, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8, %rbx, 8)

    incq %rbx
    jmp .L_scale_scalar_loop

.L_end_scale:
    # Advance to next row i
    leaq (%r8, %rsi, 8), %r8            # r8 += 8*n
    incq %r9
    jmp .L_outer_i

.L_done:
    vzeroupper
    popq %r12
    popq %rbx
    ret

.size trmm, .-trmm
