.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments (w, x, y, z) after 5 pushes (40 bytes)
    movq 48(%rsp), %r10      # w
    movq 56(%rsp), %r11      # x
    movq 64(%rsp), %rbx      # y
    movq 72(%rsp), %r12      # z

    # rdi = n (keep throughout)
    # Compute vector loop limit (n & -4) into r15
    movq %rdi, %rax
    andq $-4, %rax
    movq %rax, %r15          # r15 = n & -4

    # r13 = base pointer of A (row-major)
    movq %rsi, %r13
    xorq %r14, %r14          # row index i = 0

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
.Lstep1_outer:
    # Broadcast u1[i] and u2[i]
    vmovsd (%rdx, %r14, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd (%r8, %r14, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq %rax, %rax          # column index j = 0
    cmpq %r15, %rax
    jge .Lstep1_vec_done
.Lstep1_inner_vec:
    vmovupd (%r13, %rax, 8), %ymm4   # A[i][j..j+3]
    vmovupd (%rcx, %rax, 8), %ymm5   # v1[j..j+3]
    vmovupd (%r9, %rax, 8), %ymm6    # v2[j..j+3]
    vmulpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rax, 8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .Lstep1_inner_vec
.Lstep1_vec_done:

    # Scalar tail for row i
    movq %r15, %rax
.Lstep1_inner_scalar:
    cmpq %rdi, %rax
    jge .Lstep1_row_done
    vmovsd (%r13, %rax, 8), %xmm4
    vmovsd (%rcx, %rax, 8), %xmm5
    vmovsd (%r9, %rax, 8), %xmm6
    vmulsd %xmm2, %xmm5, %xmm5
    vmulsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r13, %rax, 8)
    incq %rax
    jmp .Lstep1_inner_scalar

.Lstep1_row_done:
    # Advance to next row: r13 += n*8
    leaq (%r13, %rdi, 8), %r13
    incq %r14
    cmpq %rdi, %r14
    jl .Lstep1_outer

    # ------------------------------------------------------------
    # Step 2: x += beta * A^T * y
    # ------------------------------------------------------------
    movq %rsi, %r13          # r13 = A base
    xorq %r14, %r14          # row index j = 0
.Lstep2_outer:
    # Load y[j], multiply by beta, broadcast
    vmovsd (%rbx, %r14, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2       # xmm2 = beta * y[j]
    vbroadcastsd %xmm2, %ymm2

    xorq %rax, %rax          # column index i = 0
    cmpq %r15, %rax
    jge .Lstep2_vec_done
.Lstep2_inner_vec:
    vmovupd (%r11, %rax, 8), %ymm3   # x[i..i+3]
    vmovupd (%r13, %rax, 8), %ymm4   # A[j][i..i+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax, 8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .Lstep2_inner_vec
.Lstep2_vec_done:

    # Scalar tail
    movq %r15, %rax
.Lstep2_inner_scalar:
    cmpq %rdi, %rax
    jge .Lstep2_row_done
    vmovsd (%r11, %rax, 8), %xmm3
    vmovsd (%r13, %rax, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r11, %rax, 8)
    incq %rax
    jmp .Lstep2_inner_scalar

.Lstep2_row_done:
    leaq (%r13, %rdi, 8), %r13
    incq %r14
    cmpq %rdi, %r14
    jl .Lstep2_outer

    # ------------------------------------------------------------
    # Step 3: x += z
    # ------------------------------------------------------------
    xorq %rax, %rax
    cmpq %r15, %rax
    jge .Lstep3_scalar
.Lstep3_vec:
    vmovupd (%r11, %rax, 8), %ymm2
    vmovupd (%r12, %rax, 8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)
    addq $4, %rax
    cmpq %r15, %rax
    jl .Lstep3_vec
.Lstep3_scalar:
    cmpq %rdi, %rax
    jge .Lstep3_done
    vmovsd (%r11, %rax, 8), %xmm2
    vmovsd (%r12, %rax, 8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r11, %rax, 8)
    incq %rax
    jmp .Lstep3_scalar
.Lstep3_done:

    # ------------------------------------------------------------
    # Step 4: w += alpha * A * x
    # ------------------------------------------------------------
    movq %rsi, %r13          # r13 = A base
    xorq %r14, %r14          # row index i = 0
.Lstep4_outer:
    vxorpd %ymm4, %ymm4, %ymm4   # vector accumulator (4 lanes)
    vxorpd %xmm5, %xmm5, %xmm5   # scalar tail accumulator
    xorq %rax, %rax          # column index j = 0
    cmpq %r15, %rax
    jge .Lstep4_vec_done
.Lstep4_inner_vec:
    vmovupd (%r13, %rax, 8), %ymm2   # A[i][j..j+3]
    vmovupd (%r11, %rax, 8), %ymm3   # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    addq $4, %rax
    cmpq %r15, %rax
    jl .Lstep4_inner_vec
.Lstep4_vec_done:
.Lstep4_inner_scalar:
    cmpq %rdi, %rax
    jge .Lstep4_dot_done
    vmovsd (%r13, %rax, 8), %xmm2
    vmovsd (%r11, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5      # accumulate tail in xmm5
    incq %rax
    jmp .Lstep4_inner_scalar
.Lstep4_dot_done:
    # Horizontal sum of ymm4 (4 doubles)
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    # Add tail sum
    vaddsd %xmm5, %xmm4, %xmm4
    # Multiply by alpha (xmm0)
    vmulsd %xmm0, %xmm4, %xmm4
    # Add to w[i]
    vmovsd (%r10, %r14, 8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r10, %r14, 8)

    # Next row
    leaq (%r13, %rdi, 8), %r13
    incq %r14
    cmpq %rdi, %r14
    jl .Lstep4_outer

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemver, .-gemver
