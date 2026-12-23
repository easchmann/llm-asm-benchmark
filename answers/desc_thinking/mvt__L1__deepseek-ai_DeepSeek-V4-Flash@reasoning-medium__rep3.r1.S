.section .text
.globl mvt
.type mvt, @function
mvt:
    pushq %rbp
    movq %rsp, %rbp

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          # n
    movq %rsi, %rbx          # x1
    movq %rdx, %r12          # x2
    movq %rcx, %r13          # y_1
    movq %r8, %r14           # y_2
    movq %r9, %rsi           # A

    xorl %r10d, %r10d        # i = 0

.L_row_loop:
    cmpq %r15, %r10
    jge .L_done

    # n_sse = n / 4, n_rem = n % 4
    movq %r15, %rax
    movq %rax, %rdx
    shrq $2, %rdx
    movq %rdx, %r8           # n_sse
    andq $3, %rax
    movq %rax, %rcx          # n_rem

    # row_start = A + i * n, scaled by 8 for double
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%rsi, %rax, 8), %r9

    vbroadcastsd (%r14, %r10, 8), %ymm12   # y_2[i] broadcast
    vmovsd (%r14, %r10, 8), %xmm15         # y_2[i] scalar

    vxorpd %ymm13, %ymm13, %ymm13          # vector sum accumulator
    vxorpd %xmm14, %xmm14, %xmm14          # scalar sum for x1

    xorl %r11d, %r11d                      # j = 0

    testq %r8, %r8
    jz .L_rem_loop

    movq %r8, %rdx
.L_chunk_loop:
    vmovupd (%r13, %r11, 8), %ymm0         # y_1[j..j+3]
    vmovupd (%r9, %r11, 8), %ymm1          # A[i][j..j+3]

    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm13, %ymm13           # sum1 vector

    vmovupd (%r12, %r11, 8), %ymm3         # x2[j..j+3]
    vmulpd %ymm1, %ymm12, %ymm4            # A[i][j..j+3] * y_2[i]
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r12, %r11, 8)         # store x2 update

    addq $4, %r11
    decq %rdx
    jnz .L_chunk_loop

    # Reduce vector sum into xmm14
    vextractf128 $1, %ymm13, %xmm0
    vaddpd %xmm0, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14

.L_rem_loop:
    testq %rcx, %rcx
    jz .L_end_row

.L_rem_elem:
    # x1 sum: A[i][j] * y_1[j]
    movsd (%r9, %r11, 8), %xmm0
    movsd (%r13, %r11, 8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm14

    # x2 update: A[i][j] * y_2[i]
    movsd (%r9, %r11, 8), %xmm1
    mulsd %xmm15, %xmm1
    movsd (%r12, %r11, 8), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12, %r11, 8)

    incq %r11
    decq %rcx
    jnz .L_rem_elem

.L_end_row:
    movsd (%rbx, %r10, 8), %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, (%rbx, %r10, 8)

    incq %r10
    jmp .L_row_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
