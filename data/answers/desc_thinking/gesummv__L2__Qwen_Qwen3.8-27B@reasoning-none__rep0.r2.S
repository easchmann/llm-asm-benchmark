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
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save stack args: x was at [old_rsp+8], y at [old_rsp+16]
    # After 5 pushes, old rsp = %rsp - 40
    # So x = [rsp - 40 + 8] = [rsp - 32]
    #    y = [rsp - 40 + 16] = [rsp - 24]
    movq    -32(%rsp), %rbx      # x
    movq    -24(%rsp), %r10      # y

    movq    %rdi, %r11           # n
    movq    %rcx, %r12           # A
    movq    %r8,  %r13           # B
    movq    %r9,  %r14           # tmp
    # alpha in %rsi, beta in %rdx

    # Compute tmp = A * x
    # tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    movq    $0, %r15             # i = 0

outer_tmp:
    cmpq    %r11, %r15
    jge     tmp_done

    # Compute dot product of A row i and x
    imulq   %r11, %r15, %rax     # rax = i * n
    leaq    (%r12, %rax, 8), %rcx   # rcx = &A[i*n]

    xorpd   %xmm0, %xmm0         # sum = 0.0
    movq    $0, %rax              # j = 0

inner_tmp:
    cmpq    %r11, %rax
    jge     inner_tmp_done

    movsd   (%rcx, %rax, 8), %xmm1
    movsd   (%rbx, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    $1, %rax
    jmp     inner_tmp

inner_tmp_done:
    # Store tmp[i] = xmm0
    movsd   %xmm0, (%r14, %r15, 8)

    addq    $1, %r15
    jmp     outer_tmp

tmp_done:
    # Now compute y[i] = alpha * tmp[i] + beta * dot(B row i, x)
    movq    $0, %r15

outer_y:
    cmpq    %r11, %r15
    jge     done

    # alpha * tmp[i]
    movsd   %rsi, %xmm0          # alpha
    movsd   (%r14, %r15, 8), %xmm1    # tmp[i]
    mulsd   %xmm0, %xmm1         # alpha * tmp[i]

    # Compute dot(B row i, x)
    imulq   %r11, %r15, %rax     # rax = i * n
    leaq    (%r13, %rax, 8), %rcx # rcx = &B[i*n]

    xorpd   %xmm2, %xmm2         # sum = 0.0
    movq    $0, %rax              # j = 0

inner_y:
    cmpq    %r11, %rax
    jge     inner_y_done

    movsd   (%rcx, %rax, 8), %xmm3
    movsd   (%rbx, %rax, 8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    addq    $1, %rax
    jmp     inner_y

inner_y_done:
    # y[i] = xmm1 + beta * xmm2
    movsd   %rdx, %xmm3          # beta
    mulsd   %xmm3, %xmm2         # beta * dot
    addsd   %xmm2, %xmm1         # alpha*tmp[i] + beta*dot

    movsd   %xmm1, (%r10, %r15, 8)    # y[i] = result

    addq    $1, %r15
    jmp     outer_y

done:
    # Clean up
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
