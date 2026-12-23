.section .text
.globl mvt
.type mvt, @function
mvt:
    pushq %rbp
    movq %rsp, %rbp
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers for stability
    movq %rdi, %r15          # n
    movq %rsi, %rbx          # x1
    movq %rdx, %r12          # x2
    movq %rcx, %r13          # y_1
    movq %r8, %r14           # y_2
    movq %r9, %rsi           # A

    # i = 0
    xorl %r10d, %r10d

.L_row_loop:
    cmpq %r15, %r10
    jge .L_done

    # Compute n_sse = n / 4  and n_rem = n % 4 for this row
    movq %r15, %rax
    movq %rax, %rdx
    shrq $2, %rdx            # rdx = n_sse
    movq %rdx, %r8           # r8 = n_sse (constant for this row)
    andq $3, %rax
    movq %rax, %rcx          # rcx = n_rem

    # Compute row_start = A + i * n
    movq %r10, %rax
    imulq %r15, %rax         # i*n
    leaq (%rsi,%rax), %r9    # r9 = &A[i][0]

    # Load y2_i as vector (broadcast) and scalar
    vbroadcastsd (%r14,%r10,8), %ymm12   # y2_i in all 4 lanes
    vmovsd (%r14,%r10,8), %xmm15         # y2_i scalar (for remainder)

    # Zero accumulator for sum1
    vxorpd %ymm13, %ymm13, %ymm13    # vector accumulator (chunks)
    vxorpd %xmm14, %xmm14, %xmm14    # scalar accumulator (sum1)

    # j = 0
    xorl %r11d, %r11d

    # If n_sse == 0, skip vectorized loop
    testq %r8, %r8
    jz .L_rem_loop

    # chunk loop counter = n_sse
    movq %r8, %rdx

.L_chunk_loop:
    # Load y_1[j..j+3]
    vmovupd (%r13,%r11,8), %ymm0
    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm1
    # A * y_1
    vmulpd %ymm0, %ymm1, %ymm2
    # accumulate sum1 vector
    vaddpd %ymm2, %ymm13, %ymm13

    # Update x2[j..j+3] : x2 += A * y2_i
    vmovupd (%r12,%r11,8), %ymm3       # load current x2
    vmulpd %ymm1, %ymm12, %ymm4        # A * y2_i
    vaddpd %ymm3, %ymm4, %ymm3         # x2 + A*y2_i
    vmovupd %ymm3, (%r12,%r11,8)       # store back

    addq $4, %r11
    decq %rdx
    jnz .L_chunk_loop

    # Reduce vector accumulator to scalar and add to sum1
    vextractf128 $1, %ymm13, %xmm0
    vaddpd %xmm0, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14   # add chunk sum to total sum1

.L_rem_loop:
    testq %rcx, %rcx
    jz .L_end_row

.L_rem_elem:
    # scalar : A[i][j] * y_1[j]
    movsd (%r9,%r11,8), %xmm0        # A[i][j]
    movsd (%r13,%r11,8), %xmm1       # y_1[j]
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm14              # sum1 += A*y_1[j]

    # update x2[j] : x2[j] += A[i][j] * y_2[i]
    movsd (%r9,%r11,8), %xmm1        # A[i][j]
    mulsd %xmm15, %xmm1              # A * y2_i
    movsd (%r12,%r11,8), %xmm0       # x2[j]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%r11,8)

    incq %r11
    decq %rcx
    jnz .L_rem_elem

.L_end_row:
    # x1[i] += sum1
    movsd (%rbx,%r10,8), %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, (%rbx,%r10,8)

    incq %r10
    jmp .L_row_loop

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
