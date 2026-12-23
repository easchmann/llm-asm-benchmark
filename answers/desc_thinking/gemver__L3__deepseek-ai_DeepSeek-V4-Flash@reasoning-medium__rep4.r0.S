.section .text
.globl gemver
gemver:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments (after pushes)
    mov 56(%rsp), %r10   # w
    mov 64(%rsp), %r11   # x
    mov 72(%rsp), %r12   # y
    mov 80(%rsp), %r13   # z

    # Save parameters
    mov %rdi, %r15        # n
    movapd %xmm0, %xmm14  # alpha
    movapd %xmm1, %xmm15  # beta

    # rbp = n * 8 (byte stride between matrix rows)
    mov %r15, %rbp
    shl $3, %rbp

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    mov %rsi, %r14         # A_row = A
    xor %edi, %edi         # i = 0
.L_A_loop_i:
    cmp %r15, %rdi
    jae .L_A_done

    # scalar u1[i], u2[i]
    movsd (%rdx, %rdi, 8), %xmm12
    movsd (%r8, %rdi, 8), %xmm13
    vbroadcastsd %xmm12, %ymm0   # broadcast u1_i
    vbroadcastsd %xmm13, %ymm1   # broadcast u2_i

    xor %ebx, %ebx         # j = 0
.L_A_inner:
    cmp %r15, %rbx
    jae .L_A_row_done

    # check if at least 4 elements remain
    mov %r15, %rax
    sub %rbx, %rax
    cmp $4, %rax
    jl .L_A_tail

    vmovupd (%rcx, %rbx, 8), %ymm2   # v1[j..j+3]
    vmovupd (%r9, %rbx, 8), %ymm3    # v2[j..j+3]
    vmulpd %ymm2, %ymm0, %ymm2       # u1_i * v1
    vmulpd %ymm3, %ymm1, %ymm3       # u2_i * v2
    vaddpd %ymm3, %ymm2, %ymm2       # sum
    vmovupd (%r14, %rbx, 8), %ymm4   # A[i*n+j..]
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r14, %rbx, 8)
    add $4, %rbx
    jmp .L_A_inner

.L_A_tail:
    # scalar remainder
    movsd (%rcx, %rbx, 8), %xmm2
    mulsd %xmm12, %xmm2
    movsd (%r9, %rbx, 8), %xmm3
    mulsd %xmm13, %xmm3
    addsd %xmm3, %xmm2
    movsd (%r14, %rbx, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r14, %rbx, 8)
    inc %rbx
    cmp %r15, %rbx
    jb .L_A_tail

.L_A_row_done:
    add %rbp, %r14         # A_row += n*8
    inc %rdi
    jmp .L_A_loop_i
.L_A_done:

    # ------------------------------------------------------------
    # Step 2: x += z + beta * A^T * y
    # First add z to x
    xor %edi, %edi         # i = 0
.L_z_add_loop:
    cmp %r15, %rdi
    jae .L_z_add_done
    mov %r15, %rax
    sub %rdi, %rax
    cmp $4, %rax
    jl .L_z_add_tail

    vmovupd (%r11, %rdi, 8), %ymm0   # x[i..]
    vmovupd (%r13, %rdi, 8), %ymm1   # z[i..]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rdi, 8)
    add $4, %rdi
    jmp .L_z_add_loop

.L_z_add_tail:
    movsd (%r11, %rdi, 8), %xmm0
    addsd (%r13, %rdi, 8), %xmm0
    movsd %xmm0, (%r11, %rdi, 8)
    inc %rdi
    cmp %r15, %rdi
    jb .L_z_add_tail
.L_z_add_done:

    # Now accumulate beta * y[j] * A[j*n+i] into x[i]
    mov %rsi, %r14         # A_row = A
    xor %ebx, %ebx         # j = 0
.L_j_x_loop:
    cmp %r15, %rbx
    jae .L_j_x_done

    # scalar = beta * y[j]
    movsd (%r12, %rbx, 8), %xmm0
    mulsd %xmm15, %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %edi, %edi         # i = 0
.L_i_x_loop:
    cmp %r15, %rdi
    jae .L_i_x_done
    mov %r15, %rax
    sub %rdi, %rax
    cmp $4, %rax
    jl .L_i_x_tail

    vmovupd (%r11, %rdi, 8), %ymm1   # x[i..]
    vmovupd (%r14, %rdi, 8), %ymm2   # A[j*n+i..]
    vmulpd %ymm2, %ymm0, %ymm2       # beta*y[j] * A
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11, %rdi, 8)
    add $4, %rdi
    jmp .L_i_x_loop

.L_i_x_tail:
    movsd (%r14, %rdi, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r11, %rdi, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11, %rdi, 8)
    inc %rdi
    cmp %r15, %rdi
    jb .L_i_x_tail

.L_i_x_done:
    add %rbp, %r14         # next row of A
    inc %rbx
    jmp .L_j_x_loop
.L_j_x_done:

    # ------------------------------------------------------------
    # Step 3: w += alpha * A * x_new
    mov %rsi, %r14         # A_row = A
    xor %ebx, %ebx         # i = 0
.L_w_i_loop:
    cmp %r15, %rbx
    jae .L_w_done

    vxorpd %ymm13, %ymm13, %ymm13   # vector accumulator
    vxorpd %xmm15, %xmm15, %xmm15   # scalar tail accumulator

    xor %edi, %edi         # j = 0
.L_w_j_loop:
    cmp %r15, %rdi
    jae .L_w_reduce
    mov %r15, %rax
    sub %rdi, %rax
    cmp $4, %rax
    jl .L_w_tail

    vmovupd (%r14, %rdi, 8), %ymm0   # A[i*n+j..]
    vmovupd (%r11, %rdi, 8), %ymm1   # x[j..]
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm13, %ymm13
    add $4, %rdi
    jmp .L_w_j_loop

.L_w_tail:
    movsd (%r14, %rdi, 8), %xmm0
    mulsd (%r11, %rdi, 8), %xmm0
    addsd %xmm0, %xmm15
    inc %rdi
    cmp %r15, %rdi
    jb .L_w_tail

.L_w_reduce:
    # reduce ymm13 to scalar sum
    vextractf128 $1, %ymm13, %xmm0   # high lane
    vaddpd %xmm0, %xmm13, %xmm0       # low + high (now 128-bit)
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add
    vaddsd %xmm15, %xmm0, %xmm0       # add tail contributions

    mulsd %xmm14, %xmm0               # alpha * sum
    movsd (%r10, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rbx, 8)

    add %rbp, %r14         # next row of A
    inc %rbx
    jmp .L_w_i_loop
.L_w_done:

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
