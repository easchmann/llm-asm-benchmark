.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    vmovsd %xmm0, (%rsp)        # save alpha at 0(%rsp)
    vmovsd %xmm1, 8(%rsp)       # save beta at 8(%rsp)

    # Stack layout after prologue (rsp = original_rsp - 56):
    # 0(%rsp)    = alpha
    # 8(%rsp)    = beta
    # 16(%rsp)   = saved r15
    # 24(%rsp)   = saved r14
    # 32(%rsp)   = saved r13
    # 40(%rsp)   = saved r12
    # 48(%rsp)   = saved rbx
    # 56(%rsp)   = return address
    # 64(%rsp)   = u2 (1st stack arg)
    # 72(%rsp)   = v2
    # 80(%rsp)   = w
    # 88(%rsp)   = x
    # 96(%rsp)   = y
    # 104(%rsp)  = z

    # Register assignment:
    # R10 = n
    # R12 = n8 = n*8
    # R13 = n4_bytes = (n & ~3)*8
    # R14 = outer loop counter
    # R15 = A_base
    # Caller-saved: RAX, RCX, RDX, RSI, RDI, R8, R9, R11

    mov %rdi, %r10              # n
    mov %rcx, %r15              # A_base (4th arg in RCX)

    # Compute n8 = n*8
    mov %r10, %r12
    shl $3, %r12                # R12 = n*8

    # Compute n4_bytes = (n & ~3)*8
    mov %r10, %r13
    and $-4, %r13               # n & ~3
    shl $3, %r13                # R13 = n4_bytes

    xor %r14, %r14              # i = 0

# Stage 1: A += u1*v1^T + u2*v2^T
    # u1 in RDX, v1 in R8, u2 in R9, v2 on stack at 72(%rsp)
    mov 72(%rsp), %rbx          # v2_base
    mov %r15, %r11              # row_ptr = A_base

.Louter1:
    vmovsd (%rdx), %xmm0        # u1[i]
    vmovsd (%r9), %xmm1         # u2[i]
    vbroadcastsd %xmm0, %ymm0   # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1   # broadcast u2[i]

    mov %r8, %rax               # v1_ptr = v1_base
    mov %rbx, %rbx              # v2_ptr = v2_base (already in rbx)
    mov %r11, %rdi              # a_ptr = row_ptr

    # Vector loop: process 4 doubles at a time
    lea (%r8, %r13), %rsi       # v1_vector_end = v1_base + n4_bytes
.Linner1_vec:
    cmp %rsi, %rax
    jge .Linner1_rem
    vmovupd (%rax), %ymm2       # v1[4]
    vmovupd (%rbx), %ymm3       # v2[4]
    vmovupd (%rdi), %ymm4       # A[4]
    vmulpd %ymm0, %ymm2, %ymm2  # u1i * v1
    vmulpd %ymm1, %ymm3, %ymm3  # u2i * v2
    vaddpd %ymm3, %ymm2, %ymm2  # u1i*v1 + u2i*v2
    vaddpd %ymm2, %ymm4, %ymm4  # A + update
    vmovupd %ymm4, (%rdi)       # store
    add $32, %rax
    add $32, %rbx
    add $32, %rdi
    jmp .Linner1_vec

.Linner1_rem:
    # Remainder loop: process 1 double at a time
    lea (%r8, %r12), %rsi       # v1_end = v1_base + n8
.Linner1_rem_loop:
    cmp %rsi, %rax
    jge .Louter1_next
    vmovsd (%rax), %xmm2
    vmovsd (%rbx), %xmm3
    vmovsd (%rdi), %xmm4
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi)
    add $8, %rax
    add $8, %rbx
    add $8, %rdi
    jmp .Linner1_rem_loop

.Louter1_next:
    add $8, %rdx                # u1++
    add $8, %r9                 # u2++
    add %r12, %r11              # row_ptr += n8
    inc %r14
    cmp %r10, %r14
    jne .Louter1

# Stage 2: x = x + beta * A^T * y
    mov 88(%rsp), %rcx          # x_base (correct offset)
    mov 96(%rsp), %rdx          # y_base (correct offset)
    vmovsd 8(%rsp), %xmm0       # beta
    vbroadcastsd %xmm0, %ymm0   # ymm0 = beta

    mov %r15, %r11              # row_ptr = A_base
    xor %r14, %r14              # j = 0

.Louter2:
    vmovsd (%rdx,%r14,8), %xmm1     # y[j]
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1      # ymm1 = beta * y[j]

    mov %rcx, %rax              # x_ptr = x_base
    mov %r11, %rbx              # a_ptr = row_ptr

    # Vector loop
    lea (%rcx, %r13), %rsi      # x_vector_end
.Linner2_vec:
    cmp %rsi, %rax
    jge .Linner2_rem
    vmovupd (%rax), %ymm2       # x[4]
    vmovupd (%rbx), %ymm3       # A[4]
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    add $32, %rax
    add $32, %rbx
    jmp .Linner2_vec

.Linner2_rem:
    lea (%rcx, %r12), %rsi      # x_end
.Linner2_rem_loop:
    cmp %rsi, %rax
    jge .Louter2_next
    vmovsd (%rax), %xmm2
    vmovsd (%rbx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    add $8, %rax
    add $8, %rbx
    jmp .Linner2_rem_loop

.Louter2_next:
    add %r12, %r11              # row_ptr += n8
    inc %r14
    cmp %r10, %r14
    jne .Louter2

# Stage 3: x = x + z
    mov 104(%rsp), %rdx         # z_base (correct offset)
    mov 88(%rsp), %rax          # x_ptr = x_base (correct offset)
    mov %rdx, %rbx              # z_ptr = z_base

    lea (88(%rsp), %r13), %rsi  # x_vector_end
.Lloop3_vec:
    cmp %rsi, %rax
    jge .Lloop3_rem
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add $32, %rax
    add $32, %rbx
    jmp .Lloop3_vec

.Lloop3_rem:
    lea (88(%rsp), %r12), %rsi  # x_end
.Lloop3_rem_loop:
    cmp %rsi, %rax
    jge .Lstage3_done
    vmovsd (%rax), %xmm0
    vmovsd (%rbx), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    add $8, %rax
    add $8, %rbx
    jmp .Lloop3_rem_loop

.Lstage3_done:

# Stage 4: w = w + alpha * A * x
    mov 80(%rsp), %rdx          # w_base (correct offset)
    vmovsd (%rsp), %xmm0        # alpha
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha

    mov 88(%rsp), %rcx          # x_base (correct offset)
    mov %r15, %r11              # row_ptr = A_base
    xor %r14, %r14              # i = 0

.Louter4:
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4  # scalar accumulator

    mov %r11, %rax              # a_ptr = row_ptr
    mov %rcx, %rbx              # x_ptr = x_base

    # Vector loop
    lea (%rcx, %r13), %rsi      # x_vector_end
.Linner4_vec:
    cmp %rsi, %rax
    jge .Linner4_rem
    vmovupd (%rax), %ymm2       # A[4]
    vmovupd (%rbx), %ymm3       # x[4]
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $32, %rax
    add $32, %rbx
    jmp .Linner4_vec

.Linner4_rem:
    lea (%rcx, %r12), %rsi      # x_end
.Linner4_rem_loop:
    cmp %rsi, %rax
    jge .Lhoriz4
    vmovsd (%rax), %xmm2
    vmovsd (%rbx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    add $8, %rax
    add $8, %rbx
    jmp .Linner4_rem_loop

.Lhoriz4:
    # Horizontal sum of ymm1 (4 partial sums)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1  # xmm1 = [p0+p2, p1+p3]
    vhaddpd %xmm1, %xmm1, %xmm1 # xmm1 = [total, total]
    vaddsd %xmm4, %xmm1, %xmm1  # add scalar remainder
    vmulsd %xmm0, %xmm1, %xmm1  # multiply by alpha
    vmovsd (%rdx), %xmm2        # w[i]
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)        # store w[i]

    add %r12, %r11              # row_ptr += n8
    add $8, %rdx                # w_ptr += 8
    inc %r14
    cmp %r10, %r14
    jne .Louter4

# Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gemver, .-gemver
