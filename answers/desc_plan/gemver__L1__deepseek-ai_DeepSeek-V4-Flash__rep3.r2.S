    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Allocate stack space for local variables (alpha, beta, and alignment)
    subq $32, %rsp
    movq %rsp, %rbp

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # Stack: [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z

    # Store important values in callee-saved registers
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = A
    movq %rdx, %r13          # r13 = u1
    movq %rcx, %r14          # r14 = v1
    movq %r8, %r15           # r15 = u2
    movq %r9, %r10           # r10 = v2

    # Get stack arguments
    movq 16(%rbp), %r11      # r11 = w
    movq 24(%rbp), %r8       # r8 = x
    movq 32(%rbp), %r9       # r9 = y
    movq 40(%rbp), %rsi      # rsi = z

    # Store alpha and beta in stack frame
    vmovsd %xmm0, 0(%rbp)    # alpha
    vmovsd %xmm1, 8(%rbp)    # beta

    # Check if n == 0 (shouldn't happen per spec but safe)
    cmpq $0, %rbx
    jle .Ldone

    # ==================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==================================================================
    xorq %rdi, %rdi          # i = 0
.Lphase1_outer:
    cmpq %rbx, %rdi
    jge .Lphase1_done

    # Load u1[i] and u2[i]
    vmovsd (%r13,%rdi,8), %xmm8
    vmovsd (%r15,%rdi,8), %xmm9

    # Broadcast to 4 lanes
    vbroadcastsd %xmm8, %ymm10   # u1[i] in all lanes
    vbroadcastsd %xmm9, %ymm11   # u2[i] in all lanes

    # Row pointer: &A[i][0]
    movq %rdi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx

    # Vectorized inner loop (4 elements at a time)
    xorq %rcx, %rcx              # j = 0
    movq %rbx, %rax
    andq $-4, %rax               # vector_count = n & ~3
    cmpq $4, %rax
    jl .Lphase1_remainder

.Lphase1_vector:
    cmpq %rax, %rcx
    jge .Lphase1_remainder

    vmovupd (%r14,%rcx,8), %ymm0    # v1[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm1    # v2[j..j+3]
    vmulpd %ymm0, %ymm10, %ymm2     # u1[i]*v1
    vmulpd %ymm1, %ymm11, %ymm3     # u2[i]*v2
    vaddpd %ymm3, %ymm2, %ymm4      # sum

    vmovupd (%rdx,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%rdx,%rcx,8)

    addq $4, %rcx
    jmp .Lphase1_vector

.Lphase1_remainder:
.Lphase1_scalar_loop:
    cmpq %rbx, %rcx
    jge .Lphase1_next_i
    vmovsd (%r14,%rcx,8), %xmm0
    vmovsd (%r10,%rcx,8), %xmm1
    vmovsd (%rdx,%rcx,8), %xmm2

    vfmadd231sd %xmm0, %xmm8, %xmm2
    vfmadd231sd %xmm1, %xmm9, %xmm2
    vmovsd %xmm2, (%rdx,%rcx,8)
    incq %rcx
    jmp .Lphase1_scalar_loop

.Lphase1_next_i:
    incq %rdi
    jmp .Lphase1_outer

.Lphase1_done:

    # ==================================================================
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j] + z[i]
    # ==================================================================
    xorq %rdi, %rdi          # i = 0
.Lphase2_outer:
    cmpq %rbx, %rdi
    jge .Lphase2_done

    # Determine how many i's in this chunk
    movq %rbx, %rax
    subq %rdi, %rax          # remaining = n - i
    cmpq $4, %rax
    jl .Lphase2_tail

    # Vectorized over 4 i's
    vxorpd %ymm8, %ymm8, %ymm8  # accumulator = 0

    xorq %rcx, %rcx          # j = 0
.Lphase2_vector_j:
    cmpq %rbx, %rcx
    jge .Lphase2_finish_j

    vmovsd (%r9,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # A[j][i..i+3]
    movq %rcx, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx    # &A[j][0]
    vmovupd (%rdx,%rdi,8), %ymm1

    vfmadd231pd %ymm1, %ymm0, %ymm8

    incq %rcx
    jmp .Lphase2_vector_j

.Lphase2_finish_j:
    vmovsd 8(%rbp), %xmm0       # beta
    vbroadcastsd %xmm0, %ymm9
    vmulpd %ymm8, %ymm9, %ymm8
    vmovupd (%r8,%rdi,8), %ymm0
    vaddpd %ymm8, %ymm0, %ymm0
    vmovupd (%rsi,%rdi,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi,8)

    addq $4, %rdi
    jmp .Lphase2_outer

.Lphase2_tail:
.Lphase2_tail_loop:
    cmpq %rbx, %rdi
    jge .Lphase2_done

    vxorpd %xmm8, %xmm8, %xmm8
    xorq %rcx, %rcx          # j = 0
.Lphase2_tail_j:
    cmpq %rbx, %rcx
    jge .Lphase2_tail_done_j
    vmovsd (%r9,%rcx,8), %xmm0
    movq %rcx, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx
    vmovsd (%rdx,%rdi,8), %xmm1
    vfmadd231sd %xmm1, %xmm0, %xmm8
    incq %rcx
    jmp .Lphase2_tail_j
.Lphase2_tail_done_j:
    vmovsd 8(%rbp), %xmm0      # beta
    vmulsd %xmm8, %xmm0, %xmm8
    vmovsd (%r8,%rdi,8), %xmm0
    vaddsd %xmm8, %xmm0, %xmm0
    vmovsd (%rsi,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rdi,8)
    incq %rdi
    jmp .Lphase2_tail_loop

.Lphase2_done:

    # ==================================================================
    # Phase 3: w[i] += alpha * sum_j A[i][j] * x[j]
    # ==================================================================
    xorq %rdi, %rdi          # i = 0
.Lphase3_outer:
    cmpq %rbx, %rdi
    jge .Lphase3_done

    # Row pointer: &A[i][0]
    movq %rdi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx

    vxorpd %ymm8, %ymm8, %ymm8

    xorq %rcx, %rcx          # j = 0
    movq %rbx, %rax
    andq $-4, %rax
    cmpq $4, %rax
    jl .Lphase3_remainder

.Lphase3_vector:
    cmpq %rax, %rcx
    jge .Lphase3_remainder

    vmovupd (%rdx,%rcx,8), %ymm0
    vmovupd (%r8,%rcx,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm8

    addq $4, %rcx
    jmp .Lphase3_vector

.Lphase3_remainder:
.Lphase3_scalar_loop:
    cmpq %rbx, %rcx
    jge .Lphase3_finish_row

    vmovsd (%rdx,%rcx,8), %xmm0
    vmovsd (%r8,%rcx,8), %xmm1
    vfmadd231sd %xmm1, %xmm0, %xmm8

    incq %rcx
    jmp .Lphase3_scalar_loop

.Lphase3_finish_row:
    # Horizontal sum of ymm8
    vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm0, %xmm8, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum in low qword

    # Multiply by alpha and add to w[i]
    vmovsd 0(%rbp), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vmovsd (%r11,%rdi,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r11,%rdi,8)

    incq %rdi
    jmp .Lphase3_outer

.Lphase3_done:

.Ldone:
    # Restore stack and callee-saved registers
    movq %rbp, %rsp
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemver, .-gemver
