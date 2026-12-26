.section .text
.global gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load w, x, y, z from stack (after 5 pushes, they are at 48,56,64,72(%rsp))
    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    # r15 = n & -4 (vector loop bound)
    movq    %rdi, %r15
    andq    $-4, %r15

    # ------------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ------------------------------------------------------------
    movq    %rsi, %r13          # current row of A
    xorq    %r14, %r14          # row index i

.Lstep1_row_loop:
    cmpq    %rdi, %r14
    jge     .Lstep1_done

    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx, %r14, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r8, %r14, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax
.Lstep1_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep1_scalar_loop

    vmovupd (%rcx, %rax, 8), %ymm4    # v1
    vmovupd (%r9, %rax, 8), %ymm5     # v2
    vmovupd (%r13, %rax, 8), %ymm6    # A[i][j:j+3]

    vmulpd  %ymm4, %ymm2, %ymm4       # u1[i]*v1
    vmulpd  %ymm5, %ymm3, %ymm5       # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4       # u1*v1 + u2*v2
    vaddpd  %ymm6, %ymm4, %ymm6       # A + ...
    vmovupd %ymm6, (%r13, %rax, 8)    # store back

    addq    $4, %rax
    jmp     .Lstep1_vec_loop

.Lstep1_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep1_row_next

    vmovsd  (%rcx, %rax, 8), %xmm4
    vmovsd  (%r9, %rax, 8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%r13, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13, %rax, 8)

    addq    $1, %rax
    jmp     .Lstep1_scalar_loop

.Lstep1_row_next:
    incq    %r14
    leaq    (%r13, %rdi, 8), %r13     # advance to next row (n*8 bytes)
    jmp     .Lstep1_row_loop

.Lstep1_done:

    # ------------------------------------------------------------
    # Step 2: x = x + beta * A^T y
    # ------------------------------------------------------------
    movq    %rsi, %r13          # reset row pointer to A
    xorq    %r14, %r14          # row index r

.Lstep2_row_loop:
    cmpq    %rdi, %r14
    jge     .Lstep2_done

    vmovsd  (%rbx, %r14, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         # beta * y[r]
    vbroadcastsd %xmm2, %ymm2           # broadcast t

    xorq    %rax, %rax
.Lstep2_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep2_scalar_loop

    vmovupd (%r11, %rax, 8), %ymm3      # x
    vmovupd (%r13, %rax, 8), %ymm4      # A[r]
    vmulpd  %ymm4, %ymm2, %ymm4         # t * A[r]
    vaddpd  %ymm4, %ymm3, %ymm3         # x + t*A
    vmovupd %ymm3, (%r11, %rax, 8)      # store x

    addq    $4, %rax
    jmp     .Lstep2_vec_loop

.Lstep2_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep2_row_next

    vmovsd  (%r11, %rax, 8), %xmm3
    vmovsd  (%r13, %rax, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rax, 8)

    addq    $1, %rax
    jmp     .Lstep2_scalar_loop

.Lstep2_row_next:
    incq    %r14
    leaq    (%r13, %rdi, 8), %r13
    jmp     .Lstep2_row_loop

.Lstep2_done:

    # ------------------------------------------------------------
    # Step 3: x = x + z
    # ------------------------------------------------------------
    xorq    %rax, %rax
.Lstep3_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep3_scalar_loop

    vmovupd (%r11, %rax, 8), %ymm2
    vmovupd (%r12, %rax, 8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)

    addq    $4, %rax
    jmp     .Lstep3_vec_loop

.Lstep3_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep3_done

    vmovsd  (%r11, %rax, 8), %xmm2
    vmovsd  (%r12, %rax, 8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11, %rax, 8)

    addq    $1, %rax
    jmp     .Lstep3_scalar_loop

.Lstep3_done:

    # ------------------------------------------------------------
    # Step 4: w = w + alpha * A x
    # ------------------------------------------------------------
    movq    %rsi, %r13          # reset row pointer to A
    xorq    %r14, %r14          # row index i

.Lstep4_row_loop:
    cmpq    %rdi, %r14
    jge     .Lstep4_done

    vxorpd  %ymm4, %ymm4, %ymm4         # zero accumulator
    xorq    %rax, %rax
.Lstep4_vec_loop:
    cmpq    %r15, %rax
    jge     .Lstep4_vec_done

    vmovupd (%r13, %rax, 8), %ymm5      # A[i]
    vmovupd (%r11, %rax, 8), %ymm6      # x
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $4, %rax
    jmp     .Lstep4_vec_loop

.Lstep4_vec_done:
    # Reduce ymm4 (4 lanes) to scalar in xmm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

.Lstep4_scalar_loop:
    cmpq    %rdi, %rax
    jge     .Lstep4_mul_alpha

    vmovsd  (%r13, %rax, 8), %xmm5
    vmovsd  (%r11, %rax, 8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $1, %rax
    jmp     .Lstep4_scalar_loop

.Lstep4_mul_alpha:
    vmulsd  %xmm0, %xmm4, %xmm4                 # alpha * dot
    vaddsd  (%r10, %r14, 8), %xmm4, %xmm4       # + w[i]
    vmovsd  %xmm4, (%r10, %r14, 8)              # store w[i]

    incq    %r14
    leaq    (%r13, %rdi, 8), %r13
    jmp     .Lstep4_row_loop

.Lstep4_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
