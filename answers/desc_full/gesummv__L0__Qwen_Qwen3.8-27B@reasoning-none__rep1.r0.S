    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4

gesummv:
    # void gesummv(long n, double alpha, double beta,
    #              const double *A, const double *B,
    #              double *tmp, const double *x, double *y)
    #
    # System V AMD64:
    # rdi  = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx  = A
    # rcx  = B
    # r8   = tmp
    # r9   = x
    # [rsp+8] = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save floating point state (xmm6-xmm15 are callee-saved)
    # We'll use xmm2 and xmm3 for alpha/beta, so save those too if we clobber them.
    # Actually, let's just save what we use. We'll use xmm4-xmm11 for computation.
    # Save xmm6-xmm11 (we'll use xmm4,5,6,7,8,9,10,11)
    # xmm6-xmm15 are callee-saved per ABI, so we must save/restore xmm6-xmm11 at minimum.
    
    # For simplicity, save all xmm6-xmm15
    subq    $96, %rsp       # 12 * 8 bytes for xmm6-xmm15
    movdqa  %xmm6, 0(%rsp)
    movdqa  %xmm7, 8(%rsp)
    movdqa  %xmm8, 16(%rsp)
    movdqa  %xmm9, 24(%rsp)
    movdqa  %xmm10, 32(%rsp)
    movdqa  %xmm11, 40(%rsp)
    movdqa  %xmm12, 48(%rsp)
    movdqa  %xmm13, 56(%rsp)
    movdqa  %xmm14, 64(%rsp)
    movdqa  %xmm15, 72(%rsp)

    # rdi = n
    # Load alpha (xmm0) into xmm2, beta (xmm1) into xmm3
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3

    # rdx = A, rcx = B, r8 = tmp, r9 = x
    # y is at [rbp+24] (let me verify)
    # Original stack: [rsp+0] = ret, [rsp+8] = y
    # After push rbp: rbp = rsp_original, [rbp+0] = rbp_old, [rbp+8] = ret... 
    # Wait: push rbp makes rsp = rsp_old - 8, rbp = rsp_old.
    # [rbp+8] = return address
    # [rbp+16] = y (was [rsp_old+8])
    movq    16(%rbp), %r11    # y -> r11
    movq    %r9, %r10         # x -> r10

    # r12 = i (outer loop counter)
    xorq    %r12, %r12

outer_loop:
    # i = r12
    # Compute A_row = A + i * n * 8
    # Compute B_row = B + i * n * 8
    movq    %rdi, %rax
    imulq   %r12, %rax
    salq    $3, %rax              # * 8
    addq    %rdx, %rax            # rax = A_row
    movq    %rax, %r13            # r13 = A_row
    leaq    0(%rcx), %rax
    addq    %rax, %rax            # No, this is wrong.
    # B_row = B + i*n*8. The offset is the same.
    # I already computed the byte offset in rax before adding rdx. Let me redo:
    movq    %rdi, %rax
    imulq   %r12, %rax
    salq    $3, %rax              # offset = i * n * 8
    leaq    (%rdx, %rax), %r13   # r13 = A_row
    leaq    (%rcx, %rax), %r14   # r14 = B_row

    # Initialize accumulators
    xorpd   %xmm4, %xmm4          # A dot accumulator (low)
    xorpd   %xmm5, %xmm5          # A dot accumulator (high) - for 128-bit, we do scalar
    # Actually for scalar, I'll just use xmm4 for A_acc and xmm6 for B_acc
    xorpd   %xmm6, %xmm6          # B dot accumulator

    # Inner loop: j from 0 to n-1
    xorq    %r15, %r15            # r15 = j

inner_loop:
    cmpq    %rdi, %r15
    jge     .inner_done

    # Load A[i*n + j], B[i*n + j], x[j]
    leaq    (%r13, %r15, 8), %rax
    leaq    (%r14, %r15, 8), %rbx
    leaq    (%r10, %r15, 8), %rcx

    movsd   (%rax), %xmm8         # A_val
    movsd   (%rbx), %xmm9         # B_val
    movsd   (%rcx), %xmm10        # x_val

    # A_acc += A_val * x_val
    mulsd   %xmm10, %xmm8
    addsd   %xmm8, %xmm4

    # B_acc += B_val * x_val
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm6

    incq    %r15
    jmp     inner_loop

inner_done:
    # tmp[i] = A_acc
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r8, %rax, 8), %rax
    movsd   %xmm4, (%rax)

    # y[i] = alpha * A_acc + beta * B_acc
    movsd   %xmm2, %xmm7          # alpha
    mulsd   %xmm4, %xmm7          # alpha * A_acc
    movsd   %xmm3, %xmm8          # beta
    mulsd   %xmm6, %xmm8          # beta * B_acc
    addsd   %xmm7, %xmm8          # alpha*A_acc + beta*B_acc
    leaq    (%r11, %rax, 0), %rax # No, I need y + i*8
    # rax = i (from the imul above, but I overwrote it)
    # Let me recompute:
    movq    %r12, %rax
    leaq    (%r11, %rax, 8), %rax
    movsd   %xmm8, (%rax)

    # Next i
    incq    %r12
    cmpq    %rdi, %r12
    jl      outer_loop

    # Epilogue
    movdqa  0(%rsp), %xmm6
    movdqa  8(%rsp), %xmm7
    movdqa  16(%rsp), %xmm8
    movdqa  24(%rsp), %xmm9
    movdqa  32(%rsp), %xmm10
    movdqa  40(%rsp), %xmm11
    movdqa  48(%rsp), %xmm12
    movdqa  56(%rsp), %xmm13
    movdqa  64(%rsp), %xmm14
    movdqa  72(%rsp), %xmm15
    addq    $96, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
    .size gesummv, .-gesummv
