.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved registers
    movq %rdi, %rbx          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # u1
    movq %r8, %r14           # v1
    movq %r9, %r15           # u2

    # Stack arguments: v2, w, x, y, z at %rbp+16,24,32,40,48
    movq 16(%rbp), %r8       # v2
    movq 24(%rbp), %r9       # w
    movq 32(%rbp), %r10      # x
    movq 40(%rbp), %r11      # y
    movq 48(%rbp), %rdx      # z

    # Keep alpha, beta
    vmovapd %xmm0, %xmm12    # alpha
    vmovapd %xmm1, %xmm13    # beta

    # Allocate temporary array for A^T*y (size n*8, aligned to 32)
    movq %rbx, %rax
    shlq $3, %rax            # n*8
    addq $31, %rax
    andq $-32, %rax
    subq %rax, %rsp
    movq %rsp, %rdi          # tmp pointer

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # ------------------------------------------------------------
    xorl %esi, %esi          # i = 0
.L_A_loop_i:
    cmpq %rbx, %rsi
    jge .L_A_loop_done

    vbroadcastsd (%r13,%rsi,8), %ymm1   # u1[i]
    vbroadcastsd (%r15,%rsi,8), %ymm2   # u2[i]

    # row_ptr = A + i*n
    movq %rsi, %rcx
    imulq %rbx, %rcx
    leaq (%r12,%rcx,8), %rcx

    xorl %edx, %edx          # j = 0
.L_A_inner:
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .L_A_inner_tail

    vmovupd (%r14,%rdx,8), %ymm3   # v1[j..j+3]
    vmovupd (%r8,%rdx,8), %ymm4    # v2[j..j+3]
    vmulpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd (%rcx,%rdx,8), %ymm5   # A[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rdx,8)

    addq $4, %rdx
    jmp .L_A_inner

.L_A_inner_tail:
    cmpq %rbx, %rdx
    jge .L_A_inner_done
    movsd (%r13,%rsi,8), %xmm6   # u1[i]
    movsd (%r15,%rsi,8), %xmm7   # u2[i]
.L_A_tail_loop:
    cmpq %rbx, %rdx
    jge .L_A_inner_done
    movsd (%r14,%rdx,8), %xmm3
    movsd (%r8,%rdx,8), %xmm4
    mulsd %xmm6, %xmm3
    mulsd %xmm7, %xmm4
    addsd %xmm4, %xmm3
    addsd (%rcx,%rdx,8), %xmm3
    movsd %xmm3, (%rcx,%rdx,8)
    incq %rdx
    jmp .L_A_tail_loop

.L_A_inner_done:
    incq %rsi
    jmp .L_A_loop_i
.L_A_loop_done:

    # ------------------------------------------------------------
    # Step 2: tmp = A^T * y, then x = x + beta*tmp + z
    # ------------------------------------------------------------

    # Zero tmp
    xorl %ecx, %ecx
    vxorpd %ymm0, %ymm0, %ymm0
.L_zero_tmp_vec:
    leaq 4(%rcx), %rax
    cmpq %rbx, %rax
    jg .L_zero_tmp_tail
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_tmp_vec
.L_zero_tmp_tail:
    cmpq %rbx, %rcx
    jge .L_zero_tmp_done
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L_zero_tmp_tail
.L_zero_tmp_done:

    # Compute tmp = A^T * y, row-wise accumulation
    xorl %esi, %esi          # i = 0
.L_x_update_i:
    cmpq %rbx, %rsi
    jge .L_x_update_done

    vbroadcastsd (%r11,%rsi,8), %ymm1   # y[i]

    # row_ptr = A + i*n
    movq %rsi, %rcx
    imulq %rbx, %rcx
    leaq (%r12,%rcx,8), %rcx

    xorl %r8d, %r8d          # j = 0
.L_x_inner:
    leaq 4(%r8), %rax
    cmpq %rbx, %rax
    jg .L_x_inner_tail

    vmovupd (%rcx,%r8,8), %ymm2    # A[i][j..]
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rdi,%r8,8), %ymm3    # tmp[j..]
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r8,8)

    addq $4, %r8
    jmp .L_x_inner

.L_x_inner_tail:
    cmpq %rbx, %r8
    jge .L_x_inner_done
    movsd (%r11,%rsi,8), %xmm5   # y[i]
    movsd (%rcx,%r8,8), %xmm2    # A[i][j]
    mulsd %xmm5, %xmm2
    addsd (%rdi,%r8,8), %xmm2
    movsd %xmm2, (%rdi,%r8,8)
    incq %r8
    jmp .L_x_inner_tail

.L_x_inner_done:
    incq %rsi
    jmp .L_x_update_i
.L_x_update_done:

    # x = x + beta * tmp + z   (vectorized)
    vbroadcastsd %xmm13, %ymm14    # beta broadcast
    xorl %esi, %esi
.L_x_final:
    cmpq %rbx, %rsi
    jge .L_x_final_done

    leaq 4(%rsi), %rax
    cmpq %rbx, %rax
    jg .L_x_final_tail

    vmovupd (%rdi,%rsi,8), %ymm1   # tmp
    vmulpd %ymm14, %ymm1, %ymm1   # beta*tmp
    vmovupd (%r10,%rsi,8), %ymm2   # x
    vaddpd %ymm1, %ymm2, %ymm1     # x+beta*tmp
    vmovupd (%rdx,%rsi,8), %ymm2   # z
    vaddpd %ymm2, %ymm1, %ymm1     # + z
    vmovupd %ymm1, (%r10,%rsi,8)

    addq $4, %rsi
    jmp .L_x_final

.L_x_final_tail:
    cmpq %rbx, %rsi
    jge .L_x_final_done
    movsd (%rdi,%rsi,8), %xmm1
    mulsd %xmm13, %xmm1
    addsd (%r10,%rsi,8), %xmm1
    addsd (%rdx,%rsi,8), %xmm1
    movsd %xmm1, (%r10,%rsi,8)
    incq %rsi
    jmp .L_x_final_tail
.L_x_final_done:

    # ------------------------------------------------------------
    # Step 3: w = w + alpha * (A * x)  (row-wise)
    # ------------------------------------------------------------
    xorl %esi, %esi          # i = 0
.L_w_update_i:
    cmpq %rbx, %rsi
    jge .L_w_done

    # row_ptr = A + i*n
    movq %rsi, %rcx
    imulq %rbx, %rcx
    leaq (%r12,%rcx,8), %rcx

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd %xmm2, %xmm2, %xmm2   # scalar tail accumulator

    xorl %r8d, %r8d          # j = 0
.L_w_inner:
    leaq 4(%r8), %rax
    cmpq %rbx, %rax
    jg .L_w_inner_tail

    vmovupd (%rcx,%r8,8), %ymm1   # A[i][j..]
    vmovupd (%r10,%r8,8), %ymm3   # x[j..]
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r8
    jmp .L_w_inner

.L_w_inner_tail:
    cmpq %rbx, %r8
    jge .L_w_reduce
    movsd (%rcx,%r8,8), %xmm1
    mulsd (%r10,%r8,8), %xmm1
    addsd %xmm1, %xmm2
    incq %r8
    jmp .L_w_inner_tail

.L_w_reduce:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm0, %xmm3, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0   # total sum

    mulsd %xmm12, %xmm0         # alpha * sum
    addsd (%r9,%rsi,8), %xmm0    # + w[i]
    movsd %xmm0, (%r9,%rsi,8)

    incq %rsi
    jmp .L_w_update_i
.L_w_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    leaq -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
