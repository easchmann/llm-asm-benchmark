    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Registers:
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   rcx = A

    # Broadcast beta into ymm2 for vector scaling
    vbroadcastsd %xmm1, %ymm2

    # Initialize i = 0
    xorq %r8, %r8

.Li_loop:
    cmpq %rdi, %r8
    jge .Ldone

    # Compute C row base = C + i*n*8
    movq %rdx, %r11
    movq %r8, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    addq %rax, %r11

    # Compute A row base = A + i*m*8
    movq %rcx, %r12
    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r12

    # ---------- Scale C row i by beta ----------
    xorq %r9, %r9              # j = 0
    movq %r8, %rbx
    incq %rbx                  # rbx = i+1 (number of elements to scale)

    # Vector loop: while j+4 <= i+1
.Lscale_vec:
    leaq 3(%r9), %rax
    cmpq %rbx, %rax
    jge .Lscale_scalar

    vmovupd (%r11,%r9,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r9,8)

    addq $4, %r9
    jmp .Lscale_vec

.Lscale_scalar:
    # scalar remainder
    cmpq %rbx, %r9
    jge .Lscale_done

.Lscale_loop:
    movsd (%r11,%r9,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r11,%r9,8)
    incq %r9
    cmpq %rbx, %r9
    jl .Lscale_loop

.Lscale_done:

    # ---------- Accumulate alpha * A_row * A_col^T ----------
    xorq %r10, %r10            # k = 0

.Lk_loop:
    cmpq %rsi, %r10
    jge .Lnext_i

    # Compute alpha_scalar = alpha * A[i*m+k]
    movsd (%r12,%r10,8), %xmm4
    mulsd %xmm0, %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Set r13 = A + k*8 (pointer to A[0][k])
    movq %rcx, %r13
    movq %r10, %rax
    shlq $3, %rax
    addq %rax, %r13

    # Also compute row stride in bytes for A (m*8)
    movq %rsi, %r14
    shlq $3, %r14   # r14 = m*8

    # j = 0
    xorq %r9, %r9

    # Vector loop: while j+4 <= i+1
.Lacc_vec:
    leaq 3(%r9), %rax
    cmpq %rbx, %rax
    jge .Lacc_scalar

    vmovupd (%r11,%r9,8), %ymm5
    vmovupd (%r13), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%r9,8)

    # Advance r13 by 4 rows (4*m*8 bytes)
    movq %r14, %rax
    shlq $2, %rax
    addq %rax, %r13

    addq $4, %r9
    jmp .Lacc_vec

.Lacc_scalar:
    # scalar remainder
    cmpq %rbx, %r9
    jge .Lacc_done

.Lacc_loop:
    movsd (%r11,%r9,8), %xmm5
    movsd (%r13), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r11,%r9,8)

    # Advance r13 by 1 row (m*8 bytes)
    addq %r14, %r13

    incq %r9
    cmpq %rbx, %r9
    jl .Lacc_loop

.Lacc_done:

    incq %r10
    jmp .Lk_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
