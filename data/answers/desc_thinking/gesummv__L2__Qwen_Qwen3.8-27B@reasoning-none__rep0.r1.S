# gesummv: y = alpha * A * x + beta * B * x
# Args (System V x86-64):
#   %rdi = n
#   %rsi = alpha
#   %rdx = beta
#   %rcx = A (const double*)
#   %r8  = B (const double*)
#   %r9  = tmp (double*)
#   [rsp+8]  = x (const double*)
#   [rsp+16] = y (double*)

    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx

    # Save stack args: x and y were at [old_rsp+8] and [old_rsp+16]
    # After pushes (8 pushes of 8 bytes = 64 bytes), old rsp is at %rbp - 64
    # So x is at %rbp - 64 + 8 = %rbp - 56
    # y is at %rbp - 64 + 16 = %rbp - 48
    movq    -56(%rbp), %rbx     # x
    movq    -48(%rbp), %r10     # y

    movq    %rdi, %r11          # n

    # Save alpha and beta to stack
    subq    $16, %rsp
    movq    %rsi, -8(%rbp)      # alpha
    movq    %rdx, -16(%rbp)     # beta

    # Compute tmp = A * x
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    movq    $0, %r12            # i = 0

outer_tmp:
    cmpq    %r11, %r12
    jge     tmp_done

    # Compute dot product of A row i and x
    imulq   %r11, %r12, %r13    # r13 = i * n
    leaq    (%rcx, %r13, 8), %r14   # r14 = &A[i*n]

    xorpd   %xmm0, %xmm0        # sum = 0.0
    movq    $0, %r15             # j = 0

inner_tmp:
    cmpq    %r11, %r15
    jge     inner_tmp_done

    movsd   (%r14, %r15, 8), %xmm1
    movsd   (%rbx, %r15, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    $1, %r15
    jmp     inner_tmp

inner_tmp_done:
    # Store tmp[i] = xmm0
    movsd   %xmm0, (%r9, %r12, 8)

    addq    $1, %r12
    jmp     outer_tmp

tmp_done:
    # Now compute y[i] = alpha * tmp[i] + beta * dot(B row i, x)
    movq    $0, %r12

outer_y:
    cmpq    %r11, %r12
    jge     done

    # alpha * tmp[i]
    movsd   -8(%rbp), %xmm0      # alpha
    movsd   (%r9, %r12, 8), %xmm1    # tmp[i]
    mulsd   %xmm0, %xmm1          # alpha * tmp[i]

    # Compute dot(B row i, x)
    imulq   %r11, %r12, %r13     # r13 = i * n
    leaq    (%r8, %r13, 8), %r14 # r14 = &B[i*n]

    xorpd   %xmm2, %xmm2         # sum = 0.0
    movq    $0, %r15              # j = 0

inner_y:
    cmpq    %r11, %r15
    jge     inner_y_done

    movsd   (%r14, %r15, 8), %xmm3
    movsd   (%rbx, %r15, 8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    addq    $1, %r15
    jmp     inner_y

inner_y_done:
    # y[i] = xmm1 + beta * xmm2
    movsd   -16(%rbp), %xmm3      # beta
    mulsd   %xmm3, %xmm2           # beta * dot
    addsd   %xmm2, %xmm1           # alpha*tmp[i] + beta*dot

    movsd   %xmm1, (%r10, %r12, 8)    # y[i] = result

    addq    $1, %r12
    jmp     outer_y

done:
    # Clean up
    addq    $16, %rsp
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gesummv, .-gesummv
