.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125
const_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.global heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Allocate stack space for A, B, max_i (32 bytes, keeps 16-byte alignment)
    sub $32, %rsp

    # Save arguments: A, B, tsteps, n
    mov %rdx, (%rsp)          # A
    mov %rcx, 8(%rsp)         # B
    mov %rdi, %r14            # tsteps
    mov %rsi, %r12            # n

    # Compute n2 = n*n
    mov %r12, %r13
    imul %r12, %r13           # r13 = n2

    # Precompute n8 = n*8, n2_8 = n2*8
    lea (%r12,%r12,8), %r8    # r8 = n8 = n*8? Wait, n*8 = n<<3. lea (%r12,%r12,8) = r12 + r12*8 = 9*n. That's wrong.
    # Correct: n*8 = n<<3. Use lea (,%r12,8), %r8
    lea (,%r12,8), %r8        # r8 = n8
    lea (,%r13,8), %r9        # r9 = n2_8

    # max_i = n-2
    mov %r12, %rax
    sub $2, %rax
    mov %rax, 16(%rsp)        # store max_i

    # max_k = n-2, vector_limit = n-5
    mov %r12, %rcx
    sub $2, %rcx              # rcx = max_k
    mov %r12, %rbp
    sub $5, %rbp              # rbp = vector_limit

    # Load constants into ymm0 (0.125) and ymm1 (0.25)
    vmovapd const_0_125(%rip), %ymm0
    vmovapd const_0_25(%rip), %ymm1

    # Check tsteps
    test %r14, %r14
    jz cleanup

t_loop:
    mov $2, %r15              # phase counter (2 phases per time step)

phase_loop:
    cmp $2, %r15
    je phase1
    # Phase 2: src = B, dst = A
    mov 8(%rsp), %rdi         # B
    mov (%rsp), %rsi          # A
    jmp phase_body

phase1:
    # Phase 1: src = A, dst = B
    mov (%rsp), %rdi          # A
    mov 8(%rsp), %rsi         # B

phase_body:
    # rdi = src_base, rsi = dst_base
    # i loop
    mov $1, %r10              # i = 1
    mov %r9, %rbx             # base_i = n2_8 (i=1)

i_loop:
    # Check i <= max_i
    mov 16(%rsp), %rax
    cmp %rax, %r10
    jg i_loop_end

    # j loop
    mov $1, %r11              # j = 1
    mov %r8, %rdx             # j_n = n8 (j=1)

j_loop:
    # Save registers that will be reused in k loop
    push %r10
    push %r11
    push %rdx
    push %rbx
    push %rdi
    push %rsi

    # Compute base pointers for this (i,j)
    # center = src_base + base_i + j_n
    mov %rdi, %r10
    add %rbx, %r10
    add %rdx, %r10

    # dst = dst_base + base_i + j_n
    mov %rsi, %r11
    add %rbx, %r11
    add %rdx, %r11

    # i+1 = src_base + base_i + n2_8 + j_n
    mov %rdi, %rsi
    add %rbx, %rsi
    add %r9, %rsi
    add %rdx, %rsi

    # i-1 = src_base + base_i - n2_8 + j_n
    mov %rdi, %rdi
    add %rbx, %rdi
    sub %r9, %rdi
    add %rdx, %rdi

    # j-1 = center - n8
    mov %r10, %rbx
    sub %r8, %rbx

    # j+1 = center + n8
    mov %r10, %rdx
    add %r8, %rdx

    # Vectorized k loop
    mov $1, %rax
    cmp $1, %rbp
    jl scalar_k_loop

vector_k_loop:
    vmovupd (%r10,%rax,8), %ymm2          # center
    vmovupd -8(%r10,%rax,8), %ymm3        # k-1
    vmovupd 8(%r10,%rax,8), %ymm4         # k+1
    vmovupd (%rbx,%rax,8), %ymm5          # j-1
    vmovupd (%rdx,%rax,8), %ymm6          # j+1
    vmovupd (%rdi,%rax,8), %ymm7          # i-1
    vmovupd (%rsi,%rax,8), %ymm8          # i+1

    vaddpd %ymm7, %ymm8, %ymm9            # i-1 + i+1
    vaddpd %ymm5, %ymm6, %ymm10           # j-1 + j+1
    vaddpd %ymm3, %ymm4, %ymm11           # k-1 + k+1
    vaddpd %ymm9, %ymm10, %ymm9
    vaddpd %ymm11, %ymm9, %ymm9           # sum_neighbors

    vmulpd %ymm0, %ymm9, %ymm9            # 0.125 * sum_neighbors
    vmulpd %ymm1, %ymm2, %ymm2            # 0.25 * center
    vaddpd %ymm9, %ymm2, %ymm2            # result

    vmovupd %ymm2, (%r11,%rax,8)          # store to dst

    add $4, %rax
    cmp %rbp, %rax
    jle vector_k_loop

scalar_k_loop:
    cmp %rcx, %rax
    jg scalar_k_end

    movsd (%r10,%rax,8), %xmm2            # center
    movsd -8(%r10,%rax,8), %xmm3          # k-1
    movsd 8(%r10,%rax,8), %xmm4           # k+1
    movsd (%rbx,%rax,8), %xmm5            # j-1
    movsd (%rdx,%rax,8), %xmm6            # j+1
    movsd (%rdi,%rax,8), %xmm7            # i-1
    movsd (%rsi,%rax,8), %xmm8            # i+1

    addsd %xmm7, %xmm8                    # i-1 + i+1
    addsd %xmm5, %xmm6                    # j-1 + j+1
    addsd %xmm3, %xmm4                    # k-1 + k+1
    addsd %xmm8, %xmm6
    addsd %xmm4, %xmm6                    # sum_neighbors
    mulsd %xmm0, %xmm6                    # 0.125 * sum
    mulsd %xmm1, %xmm2                    # 0.25 * center
    addsd %xmm6, %xmm2                    # result
    movsd %xmm2, (%r11,%rax,8)

    inc %rax
    jmp scalar_k_loop

scalar_k_end:
    # Restore registers for next j iteration
    pop %rsi
    pop %rdi
    pop %rbx
    pop %rdx
    pop %r11
    pop %r10

    # Increment j
    inc %r11
    add %r8, %rdx                         # j_n += n8
    mov %r12, %rax
    sub $2, %rax
    cmp %rax, %r11
    jle j_loop

    # Increment i
    inc %r10
    add %r9, %rbx                         # base_i += n2_8
    mov 16(%rsp), %rax
    cmp %rax, %r10
    jle i_loop

i_loop_end:
    dec %r15
    jnz phase_loop

    dec %r14
    jnz t_loop

cleanup:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
