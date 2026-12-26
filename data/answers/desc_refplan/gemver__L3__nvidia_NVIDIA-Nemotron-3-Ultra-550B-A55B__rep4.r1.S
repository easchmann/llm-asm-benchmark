.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load w, x, y, z from stack (after 5 pushes, they are at 48,56,64,72(%rsp))
    mov     48(%rsp), %r10      # w
    mov     56(%rsp), %r11      # x
    mov     64(%rsp), %rbx      # y
    mov     72(%rsp), %r12      # z

    # n is in %rdi, keep it there
    # Compute n_vec = n & -4 (largest multiple of 4 <= n)
    mov     %rdi, %r15
    and     $-4, %r15

    # Broadcast alpha and beta to YMM registers for vector use
    vbroadcastsd  %xmm0, %ymm0          # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd  %xmm1, %ymm1          # ymm1 = [beta, beta, beta, beta]

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # ------------------------------------------------------------
    mov     %rsi, %r13          # r13 = current row of A
    xor     %r14, %r14          # row index i = 0
.row_loop1:
    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd  %xmm2, %ymm2          # ymm2 = u1[i]
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd  %xmm3, %ymm3          # ymm3 = u2[i]

    xor     %rax, %rax          # column index j = 0
    cmp     %r15, %rax
    jge     .col_loop1_vec_end
.col_loop1_vec:
    vmovupd (%rcx,%rax,8), %ymm4      # v1[j:j+3]
    vmovupd (%r9,%rax,8), %ymm5       # v2[j:j+3]
    vmovupd (%r13,%rax,8), %ymm6      # A[i][j:j+3]

    vmulpd  %ymm2, %ymm4, %ymm4       # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5       # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4       # u1*v1 + u2*v2
    vaddpd  %ymm6, %ymm4, %ymm4       # + A
    vmovupd %ymm4, (%r13,%rax,8)      # store back

    add     $4, %rax
    cmp     %r15, %rax
    jl      .col_loop1_vec
.col_loop1_vec_end:

    # Scalar tail for remaining columns
    cmp     %rdi, %rax
    jge     .row_loop1_next
.col_loop1_scalar:
    vmovsd  (%rcx,%rax,8), %xmm4      # v1[j]
    vmovsd  (%r9,%rax,8), %xmm5       # v2[j]
    vmovsd  (%r13,%rax,8), %xmm6      # A[i][j]

    vmulsd  %xmm2, %xmm4, %xmm4       # u1[i]*v1[j]  (xmm2 low64 = u1[i])
    vmulsd  %xmm3, %xmm5, %xmm5       # u2[i]*v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)

    inc     %rax
    cmp     %rdi, %rax
    jl      .col_loop1_scalar

.row_loop1_next:
    lea     (%r13,%rdi,8), %r13       # advance to next row (r13 += n*8)
    inc     %r14
    cmp     %rdi, %r14
    jl      .row_loop1

    # ------------------------------------------------------------
    # Step 2: x += beta * A^T * y
    # ------------------------------------------------------------
    mov     %rsi, %r13          # reset row pointer to start of A
    xor     %r14, %r14          # row index r = 0
.row_loop2:
    # t = beta * y[r]
    vmovsd  (%rbx,%r14,8), %xmm2
    vbroadcastsd  %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2          # ymm2 = beta * y[r]

    xor     %rax, %rax
    cmp     %r15, %rax
    jge     .col_loop2_vec_end
.col_loop2_vec:
    vmovupd (%r13,%rax,8), %ymm3      # A[r][c:c+3]
    vmovupd (%r11,%rax,8), %ymm4      # x[c:c+3]

    vmulpd  %ymm2, %ymm3, %ymm3       # A * t
    vaddpd  %ymm3, %ymm4, %ymm4       # x += A*t
    vmovupd %ymm4, (%r11,%rax,8)      # store x

    add     $4, %rax
    cmp     %r15, %rax
    jl      .col_loop2_vec
.col_loop2_vec_end:

    cmp     %rdi, %rax
    jge     .row_loop2_next
.col_loop2_scalar:
    vmovsd  (%r13,%rax,8), %xmm3      # A[r][c]
    vmovsd  (%r11,%rax,8), %xmm4      # x[c]
    vmulsd  %xmm2, %xmm3, %xmm3       # A * t  (xmm2 low64 = beta*y[r])
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    inc     %rax
    cmp     %rdi, %rax
    jl      .col_loop2_scalar

.row_loop2_next:
    lea     (%r13,%rdi,8), %r13
    inc     %r14
    cmp     %rdi, %r14
    jl      .row_loop2

    # ------------------------------------------------------------
    # Step 3: x += z
    # ------------------------------------------------------------
    xor     %rax, %rax
    cmp     %r15, %rax
    jge     .vec_loop3_end
.vec_loop3:
    vmovupd (%r11,%rax,8), %ymm2      # x
    vmovupd (%r12,%rax,8), %ymm3      # z
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jl      .vec_loop3
.vec_loop3_end:

    cmp     %rdi, %rax
    jge     .step3_done
.scalar_loop3:
    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .scalar_loop3
.step3_done:

    # ------------------------------------------------------------
    # Step 4: w += alpha * A * x
    # ------------------------------------------------------------
    mov     %rsi, %r13          # reset row pointer
    xor     %r14, %r14          # row index i = 0
.row_loop4:
    vxorpd  %ymm2, %ymm2, %ymm2       # accumulator = 0
    xor     %rax, %rax
    cmp     %r15, %rax
    jge     .col_loop4_vec_end
.col_loop4_vec:
    vmovupd (%r13,%rax,8), %ymm3      # A[i][c:c+3]
    vmovupd (%r11,%rax,8), %ymm4      # x[c:c+3]
    vmulpd  %ymm4, %ymm3, %ymm3       # A * x
    vaddpd  %ymm3, %ymm2, %ymm2       # accumulate
    add     $4, %rax
    cmp     %r15, %rax
    jl      .col_loop4_vec
.col_loop4_vec_end:

    # Reduce ymm2 (4 partial sums) to scalar in xmm2
    vhaddpd %ymm2, %ymm2, %ymm2       # [a+b, a+b, c+d, c+d]
    vextractf128 $1, %ymm2, %xmm3     # xmm3 = [c+d, c+d]
    vaddsd  %xmm3, %xmm2, %xmm2       # xmm2 = a+b+c+d

    cmp     %rdi, %rax
    jge     .row_loop4_store
.col_loop4_scalar:
    vmovsd  (%r13,%rax,8), %xmm3      # A[i][c]
    vmovsd  (%r11,%rax,8), %xmm4      # x[c]
    vmulsd  %xmm4, %xmm3, %xmm3       # A * x
    vaddsd  %xmm3, %xmm2, %xmm2       # accumulate
    inc     %rax
    cmp     %rdi, %rax
    jl      .col_loop4_scalar

.row_loop4_store:
    vmulsd  %xmm0, %xmm2, %xmm2       # multiply by alpha (xmm0 low64 = alpha)
    vmovsd  (%r10,%r14,8), %xmm3      # w[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)      # store w[i]

    lea     (%r13,%rdi,8), %r13       # next row
    inc     %r14
    cmp     %rdi, %r14
    jl      .row_loop4

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size gemver, .-gemver
