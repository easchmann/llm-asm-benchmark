.section .text
.globl gemver
.type gemver, @function
gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout after pushes:
    # 0(%rsp)     : saved r15
    # 8(%rsp)     : saved r14
    # 16(%rsp)    : saved r13
    # 24(%rsp)    : saved r12
    # 32(%rsp)    : saved rbx
    # 40(%rsp)    : return address
    # 48(%rsp)    : w
    # 56(%rsp)    : x
    # 64(%rsp)    : y
    # 72(%rsp)    : z

    # Load stack arguments
    movq    48(%rsp), %rbx      # w
    movq    56(%rsp), %r12      # x
    movq    64(%rsp), %r13      # y
    movq    72(%rsp), %r14      # z

    # Save alpha and beta (caller-saved xmm0, xmm1)
    vmovapd %xmm0, %xmm12       # alpha
    vmovapd %xmm1, %xmm13       # beta

    # Registers at this point:
    # %rdi = n
    # %rsi = A
    # %rdx = u1
    # %rcx = v1
    # %r8  = u2
    # %r9  = v2
    # %rbx = w
    # %r12 = x
    # %r13 = y
    # %r14 = z
    # %xmm12 = alpha
    # %xmm13 = beta

    # ---------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ---------------------------------------------------------
    movq    %rdi, %r15          # outer loop counter = n
    testq   %r15, %r15
    jz      step1_done
    movq    %rsi, %rax          # current row pointer = A

step1_row_loop:
    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%rdx), %xmm0
    vmovsd  (%r8), %xmm1
    vbroadcastsd %xmm0, %ymm0   # u1_i
    vbroadcastsd %xmm1, %ymm1   # u2_i

    # Vectorized part (4 elements per iteration)
    movq    %rdi, %r11
    andq    $-4, %r11
    salq    $3, %r11            # %r11 = n4_bytes
    xorq    %r10, %r10          # byte offset = 0

step1_vec_loop:
    cmpq    %r11, %r10
    jge     step1_rem_loop
    vmovupd (%rcx,%r10), %ymm2      # v1 chunk
    vmovupd (%r9,%r10), %ymm3       # v2 chunk
    vmulpd  %ymm2, %ymm0, %ymm4     # u1_i * v1
    vmulpd  %ymm3, %ymm1, %ymm5     # u2_i * v2
    vaddpd  %ymm5, %ymm4, %ymm4     # sum
    vmovupd (%rax,%r10), %ymm5      # A chunk
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rax,%r10)
    addq    $32, %r10
    jmp     step1_vec_loop

step1_rem_loop:
    leaq    (,%rdi,8), %r11         # %r11 = n8_bytes
    cmpq    %r11, %r10
    jge     step1_row_end
    vmovsd  (%rcx,%r10), %xmm2
    vmovsd  (%r9,%r10), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm4     # xmm0 = u1_i
    vmulsd  %xmm1, %xmm3, %xmm5     # xmm1 = u2_i
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rax,%r10), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax,%r10)
    addq    $8, %r10
    jmp     step1_rem_loop

step1_row_end:
    leaq    (%rax,%rdi,8), %rax     # next row
    addq    $8, %rdx                # u1++
    addq    $8, %r8                 # u2++
    decq    %r15
    jnz     step1_row_loop

step1_done:

    # ---------------------------------------------------------
    # Step 2: x = x + beta * A^T * y + z
    # ---------------------------------------------------------
    # First: x += z
    vmovapd %xmm13, %xmm2           # beta -> xmm2
    movq    %rdi, %r11
    andq    $-4, %r11
    salq    $3, %r11                # n4_bytes
    xorq    %r10, %r10              # offset

step2_xz_vec:
    cmpq    %r11, %r10
    jge     step2_xz_rem
    vmovupd (%r12,%r10), %ymm0      # x
    vmovupd (%r14,%r10), %ymm1      # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r10)
    addq    $32, %r10
    jmp     step2_xz_vec

step2_xz_rem:
    leaq    (,%rdi,8), %r11         # n8_bytes
    cmpq    %r11, %r10
    jge     step2_xz_done
    vmovsd  (%r12,%r10), %xmm0
    vmovsd  (%r14,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r10)
    addq    $8, %r10
    jmp     step2_xz_rem

step2_xz_done:
    # Now x += beta * A^T * y
    movq    %rsi, %rax              # current row of A
    movq    %rdi, %r15              # row counter = n

step2_row_loop:
    vmovsd  (%r13), %xmm3           # y_i
    vmulsd  %xmm2, %xmm3, %xmm3     # factor = beta * y_i
    vbroadcastsd %xmm3, %ymm0       # broadcast factor

    movq    %rdi, %r11
    andq    $-4, %r11
    salq    $3, %r11                # n4_bytes
    xorq    %r10, %r10

step2_inner_vec:
    cmpq    %r11, %r10
    jge     step2_inner_rem
    vmovupd (%rax,%r10), %ymm1      # A chunk
    vmovupd (%r12,%r10), %ymm3      # x chunk
    vmulpd  %ymm1, %ymm0, %ymm4     # factor * A
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r10)
    addq    $32, %r10
    jmp     step2_inner_vec

step2_inner_rem:
    leaq    (,%rdi,8), %r11         # n8_bytes
    cmpq    %r11, %r10
    jge     step2_row_end
    vmovsd  (%rax,%r10), %xmm1
    vmovsd  (%r12,%r10), %xmm3
    vmulsd  %xmm0, %xmm1, %xmm1     # xmm0 = factor
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%r10)
    addq    $8, %r10
    jmp     step2_inner_rem

step2_row_end:
    leaq    (%rax,%rdi,8), %rax     # next row
    addq    $8, %r13                # y++
    decq    %r15
    jnz     step2_row_loop

    # ---------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    # ---------------------------------------------------------
    vmovapd %xmm12, %xmm0           # alpha -> xmm0
    movq    %rsi, %rax              # current row of A
    movq    %rdi, %r15              # row counter = n

step3_row_loop:
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar remainder accumulator

    movq    %rdi, %r11
    andq    $-4, %r11
    salq    $3, %r11                # n4_bytes
    xorq    %r10, %r10

step3_inner_vec:
    cmpq    %r11, %r10
    jge     step3_inner_rem
    vmovupd (%rax,%r10), %ymm2      # A chunk
    vmovupd (%r12,%r10), %ymm3      # x chunk
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $32, %r10
    jmp     step3_inner_vec

step3_inner_rem:
    leaq    (,%rdi,8), %r11         # n8_bytes
    cmpq    %r11, %r10
    jge     step3_horiz
    vmovsd  (%rax,%r10), %xmm2
    vmovsd  (%r12,%r10), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    addq    $8, %r10
    jmp     step3_inner_rem

step3_horiz:
    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     # xmm1[0] = sum of vector part
    vaddsd  %xmm5, %xmm1, %xmm1     # add remainder
    vmulsd  %xmm0, %xmm1, %xmm1     # multiply by alpha
    vmovsd  (%rbx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx)           # w[i] += alpha * dot

    leaq    (%rax,%rdi,8), %rax     # next row
    addq    $8, %rbx                # w++
    decq    %r15
    jnz     step3_row_loop

    # ---------------------------------------------------------
    # Restore callee-saved registers and return
    # ---------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.size gemver, .-gemver
