.section .text
.global gemver
.type gemver, @function
.align 16

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (w, x, y, z) after pushes
    # rsp+48 = w, rsp+56 = x, rsp+64 = y, rsp+72 = z
    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    # Registers on entry:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta
    # Keep n in rdi, compute n & -4 in r15
    movq    %rdi, %r15
    andq    $-4, %r15           # r15 = n & ~3 (vector loop limit)

    # ============================================================
    # Step 1: A += u1*v1^T + u2*v2^T
    # ============================================================
    movq    %rsi, %r13          # r13 = current row of A
    xorq    %r14, %r14          # r14 = row index i

.row_loop1:
    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vmovsd  (%r8,%r14,8),   %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax          # rax = column index j

.col_loop1_vec:
    cmpq    %r15, %rax
    jge     .col_loop1_scalar

    vmovupd (%rcx,%rax,8), %ymm4        # v1[j:j+3]
    vmovupd (%r9,%rax,8),  %ymm5        # v2[j:j+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5         # u2[i]*v2
    vmovupd (%r13,%rax,8), %ymm6        # A[i][j:j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)        # store back
    addq    $4, %rax
    jmp     .col_loop1_vec

.col_loop1_scalar:
    cmpq    %rdi, %rax
    jge     .row_loop1_next

    vmovsd  (%rcx,%rax,8), %xmm4        # v1[j]
    vmovsd  (%r9,%rax,8),  %xmm5        # v2[j]
    vmulsd  %xmm2, %xmm4, %xmm4         # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm5, %xmm5         # u2[i]*v2[j]
    vmovsd  (%r13,%rax,8), %xmm6        # A[i][j]
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)
    incq    %rax
    jmp     .col_loop1_scalar

.row_loop1_next:
    leaq    (%r13,%rdi,8), %r13         # advance to next row (r13 += n*8)
    incq    %r14
    cmpq    %rdi, %r14
    jl      .row_loop1

    # ============================================================
    # Step 2: x += beta * A^T * y
    # ============================================================
    movq    %rsi, %r13          # reset r13 to A base
    xorq    %r14, %r14          # r14 = row index r

.row_loop2:
    vmovsd  (%rbx,%r14,8), %xmm4        # y[r]
    vmulsd  %xmm1, %xmm4, %xmm4         # beta * y[r]  (xmm1 = beta)
    vbroadcastsd %xmm4, %ymm4           # broadcast t

    xorq    %rax, %rax          # rax = column index c

.col_loop2_vec:
    cmpq    %r15, %rax
    jge     .col_loop2_scalar

    vmovupd (%r13,%rax,8), %ymm5        # A[r][c:c+3]
    vmulpd  %ymm4, %ymm5, %ymm5         # t * A[r][c]
    vmovupd (%r11,%rax,8), %ymm6        # x[c:c+3]
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)        # store back
    addq    $4, %rax
    jmp     .col_loop2_vec

.col_loop2_scalar:
    cmpq    %rdi, %rax
    jge     .row_loop2_next

    vmovsd  (%r13,%rax,8), %xmm5        # A[r][c]
    vmulsd  %xmm4, %xmm5, %xmm5         # t * A[r][c]
    vmovsd  (%r11,%rax,8), %xmm6        # x[c]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    incq    %rax
    jmp     .col_loop2_scalar

.row_loop2_next:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .row_loop2

    # ============================================================
    # Step 3: x += z
    # ============================================================
    xorq    %rax, %rax

.vec_loop3:
    cmpq    %r15, %rax
    jge     .scalar_loop3

    vmovupd (%r11,%rax,8), %ymm2        # x
    vmovupd (%r12,%rax,8), %ymm3        # z
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .vec_loop3

.scalar_loop3:
    cmpq    %rdi, %rax
    jge     .step3_done

    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .scalar_loop3

.step3_done:

    # ============================================================
    # Step 4: w += alpha * A * x
    # ============================================================
    movq    %rsi, %r13          # reset r13 to A base
    xorq    %r14, %r14          # r14 = row index i

.row_loop4:
    vxorpd  %ymm6, %ymm6, %ymm6       # accumulator = 0
    xorq    %rax, %rax

.col_loop4_vec:
    cmpq    %r15, %rax
    jge     .col_loop4_tail

    vmovupd (%r13,%rax,8), %ymm4        # A[i][j:j+3]
    vmovupd (%r11,%rax,8), %ymm5        # x[j:j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    addq    $4, %rax
    jmp     .col_loop4_vec

.col_loop4_tail:
    # Tail handling: accumulate products into correct lanes using red zone
    movq    %rdi, %rcx
    subq    %rax, %rcx          # rcx = n - rax (tail count, 0-3)
    jz      .dot_done

    vxorpd  %ymm7, %ymm7, %ymm7
    vmovupd %ymm7, -32(%rsp)    # zero tail accumulator in red zone

.tail_loop:
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    # Add to red zone slot (rax - r15) * 8
    movq    %rax, %rdx
    subq    %r15, %rdx
    leaq    -32(%rsp,%rdx,8), %rdx
    vaddsd  %xmm4, (%rdx), %xmm4
    vmovsd  %xmm4, (%rdx)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .tail_loop

    vmovupd -32(%rsp), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6

.dot_done:
    # Horizontal sum of ymm6 (4 lanes)
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6         # total sum in low 64 bits of xmm6

    # Multiply by alpha (xmm0)
    vmulsd  %xmm0, %xmm6, %xmm6

    # Add to w[i]
    vmovsd  (%r10,%r14,8), %xmm7        # w[i]
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r10,%r14,8)

    # Next row
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .row_loop4

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
