.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    # Allocate space for alpha and beta on stack
    sub $16, %rsp
    vmovsd %xmm0, (%rsp)        # save alpha
    vmovsd %xmm1, 8(%rsp)       # save beta

    # Register assignment:
    # R10 = n
    # R11 = row_ptr (A + i*n*8)
    # R12 = n8 (n*8)
    # R13 = v1_end / x_end
    # R14 = loop counter (i, j)
    # RSI = A_base (constant)
    # RDX, RCX, R8, R9 = u1, v1, u2, v2 initially, later reused
    # RBX, RAX, RDI = inner loop pointers

    mov %rdi, %r10              # n
    # compute n8 = n*8
    mov %r10, %r12
    shl $3, %r12                # R12 = n*8
    # v1_end = v1_base + n8
    mov %rcx, %r13
    add %r12, %r13              # R13 = v1_end
    # row_ptr = A_base
    mov %rsi, %r11
    # u1_ptr in RDX, u2_ptr in R8, v1_base in RCX, v2_base in R9
    xor %r14, %r14              # i = 0

# Stage 1: A += u1*v1^T + u2*v2^T
.Louter1:
    vmovsd (%rdx), %xmm0        # u1[i]
    vmovsd (%r8), %xmm1         # u2[i]
    vbroadcastsd %xmm0, %ymm0   # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1   # broadcast u2[i]

    mov %rcx, %rax              # v1_ptr = v1_base
    mov %r9, %rbx               # v2_ptr = v2_base
    mov %r11, %rdi              # a_ptr = row_ptr

.Linner1:
    cmp %r13, %rax
    jge .Linner1_done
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
    jmp .Linner1

.Linner1_done:
    # Remainder loop
.Lrem1:
    cmp %r13, %rax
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
    jmp .Lrem1

.Louter1_next:
    add %r12, %r11              # row_ptr += n8
    add $8, %rdx                # u1_ptr += 8
    add $8, %r8                 # u2_ptr += 8
    inc %r14
    cmp %r10, %r14
    jne .Louter1

# Stage 2: x = x + beta * A^T * y
    # Load x_base and y_base from stack
    # Stack layout: rsp -> alpha, 8->beta, 16->r14, 24->r13, 32->r12, 40->rbx, 48->ret, 56->w, 64->x, 72->y, 80->z
    mov 64(%rsp), %rcx          # x_base
    mov 72(%rsp), %rdx          # y_base
    # Load beta and broadcast
    vmovsd 8(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = beta
    # x_end = x_base + n8
    mov %rcx, %r13
    add %r12, %r13              # R13 = x_end
    # row_ptr = A_base
    mov %rsi, %r11
    xor %r14, %r14              # j = 0

.Louter2:
    vmovsd (%rdx,%r14,8), %xmm1     # y[j]
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1      # ymm1 = beta * y[j]

    mov %rcx, %rax              # x_ptr = x_base
    mov %r11, %rbx              # a_ptr = row_ptr

.Linner2:
    cmp %r13, %rax
    jge .Linner2_done
    vmovupd (%rax), %ymm2       # x[4]
    vmovupd (%rbx), %ymm3       # A[4]
    vmulpd %ymm1, %ymm3, %ymm3  # beta*yj * A
    vaddpd %ymm3, %ymm2, %ymm2  # x + ...
    vmovupd %ymm2, (%rax)       # store
    add $32, %rax
    add $32, %rbx
    jmp .Linner2

.Linner2_done:
.Lrem2:
    cmp %r13, %rax
    jge .Louter2_next
    vmovsd (%rax), %xmm2
    vmovsd (%rbx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    add $8, %rax
    add $8, %rbx
    jmp .Lrem2

.Louter2_next:
    add %r12, %r11              # row_ptr += n8
    inc %r14
    cmp %r10, %r14
    jne .Louter2

# Stage 3: x = x + z
    mov 80(%rsp), %rdx          # z_base
    mov %rcx, %rax              # x_ptr = x_base
    mov %rdx, %rbx              # z_ptr = z_base

.Lloop3:
    cmp %r13, %rax
    jge .Lrem3
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add $32, %rax
    add $32, %rbx
    jmp .Lloop3

.Lrem3:
    cmp %r13, %rax
    jge .Lstage3_done
    vmovsd (%rax), %xmm0
    vmovsd (%rbx), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    add $8, %rax
    add $8, %rbx
    jmp .Lrem3

.Lstage3_done:

# Stage 4: w = w + alpha * A * x
    mov 56(%rsp), %rdx          # w_base
    vmovsd (%rsp), %xmm0        # alpha
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha
    # row_ptr = A_base
    mov %rsi, %r11
    xor %r14, %r14              # i = 0

.Louter4:
    vxorpd %ymm1, %ymm1, %ymm1  # clear accumulator (vector part)
    vxorpd %xmm4, %xmm4, %xmm4  # clear scalar remainder sum
    mov %r11, %rax              # a_ptr = row_ptr
    mov %rcx, %rbx              # x_ptr = x_base

.Linner4:
    cmp %r13, %rax
    jge .Linner4_done
    vmovupd (%rax), %ymm2       # A[4]
    vmovupd (%rbx), %ymm3       # x[4]
    vmulpd %ymm2, %ymm3, %ymm2  # A * x
    vaddpd %ymm2, %ymm1, %ymm1  # accumulate
    add $32, %rax
    add $32, %rbx
    jmp .Linner4

.Linner4_done:
.Lrem4:
    cmp %r13, %rax
    jge .Lhoriz4
    vmovsd (%rax), %xmm2
    vmovsd (%rbx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4  # accumulate in scalar
    add $8, %rax
    add $8, %rbx
    jmp .Lrem4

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
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gemver, .-gemver
