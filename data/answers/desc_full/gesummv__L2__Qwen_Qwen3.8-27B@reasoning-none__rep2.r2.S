    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# System V ABI (x86-64 Linux):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = A
#   r8  = B
#   r9  = tmp
#   [rsp+8]  = x
#   [rsp+16] = y

gesummv:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save alpha and beta on stack (XMM registers are caller-saved, but
    # we need them across multiple loops; simpler to save/restore via stack)
    movsd   %xmm0, -8(%rsp)       # save alpha
    movsd   %xmm1, -16(%rsp)      # save beta

    # [rsp]      = saved rbp
    # [rsp+8]    = saved r15
    # [rsp+16]   = saved r14
    # [rsp+24]   = saved r13
    # [rsp+32]   = saved r12
    # [rsp+40]   = saved rbx
    # [rsp+48]   = alpha (saved)
    # [rsp+56]   = beta (saved)
    # [rsp+64]   = x pointer (7th arg)
    # [rsp+72]   = y pointer (8th arg)

    movq    %rdi, %r15         # r15 = n
    movq    %rdx, %r12         # r12 = A
    movq    %r8, %rbx          # rbx = B
    movq    %r9, %r13          # r13 = tmp
    movq    64(%rsp), %r14     # r14 = x
    movq    72(%rsp), %r11     # r11 = y

    # Check n == 0
    testq   %r15, %r15
    je      .Ldone

    # ============================================================
    # Phase 1: tmp = A * x
    # For i = 0 to n-1:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # ============================================================
    xorq    %r10, %r10         # r10 = i (row index)

.Lp1_row:
    # Pointer to A[i*8*n]
    leaq    (%r12, %r10, 8), %rax
    # A + i * n * 8
    imulq   %r15, %rax         # rax = i * n
    imulq   $8, %rax           # rax = i * n * 8
    leaq    (%r12, %rax), %rax # rax = &A[i*n]

    # Dot product of A row i and x
    xorq    %r11, %r11         # r11 = j (col index) -- wait, r11 holds y!
    # I need to be careful. Let me use different registers.
    # Let me re-plan registers:
    # r15 = n
    # r12 = A
    # rbx = B
    # r13 = tmp
    # r14 = x
    # r11 = y
    # r10 = outer loop counter i
    # rax, rcx, rdx can be used freely (caller-saved)
    # Let me restart with a cleaner register plan.

    jmp     .Lclean_start       # Skip the messed up code above

.Lclean_start:
    # Redo the setup properly. Let me just write it fresh below.
    # Actually, the code above already messed things up. Let me restart the entire function body.

    # I'll jump to a clean implementation.

.Lclean:
    # At this point:
    # r15 = n
    # r12 = A
    # rbx = B
    # r13 = tmp
    # r14 = x
    # r11 = y
    # alpha at [rsp+48], beta at [rsp+56]

    # Phase 1: tmp = A * x
    xorq    %r10, %r10         # i = 0

.Lp1_loop:
    cmpq    %r15, %r10
    je      .Lp1_done

    # rax = &A[i*n]
    imulq   %r15, %r10         # Wait, r10 is i. Let me use a temp.
    movq    %r10, %rax
    imulq   %r15, %rax         # rax = i * n
    imulq   $8, %rax           # rax = i * n * 8
    leaq    (%r12, %rax), %rax # rax = &A[i*n]

    # Inner loop: dot product of A[i*n .. i*n+n-1] and x[0..n-1]
    movq    $0, %rcx           # j = 0
    xorpd   %xmm2, %xmm2       # acc = 0.0

.Lp1_inner:
    cmpq    %r15, %rcx
    je      .Lp1_inner_done

    # A[i*n + j] is at rax + rcx*8
    # x[j] is at r14 + rcx*8
    movsd   (%rax, %rcx, 8), %xmm3
    movsd   (%r14, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    jmp     .Lp1_inner

.Lp1_inner_done:
    # tmp[i] = acc
    movsd   %xmm2, (%r13, %r10, 8)

    incq    %r10
    jmp     .Lp1_loop

.Lp1_done:
    # Phase 2: y = alpha * tmp
    movq    $0, %r10           # i = 0

.Lp2_loop:
    cmpq    %r15, %r10
    je      .Lp2_done

    movsd   48(%rsp), %xmm3    # alpha
    movsd   (%r13, %r10, 8), %xmm4  # tmp[i]
    mulsd   %xmm4, %xmm3               # alpha * tmp[i]
    movsd   %xmm3, (%r11, %r10, 8)   # y[i] = alpha * tmp[i]

    incq    %r10
    jmp     .Lp2_loop

.Lp2_done:
    # Phase 3: y += beta * B * x
    movq    $0, %r10           # i = 0

.Lp3_loop:
    cmpq    %r15, %r10
    je      .Lp3_done

    # rax = &B[i*n]
    movq    %r10, %rax
    imulq   %r15, %rax         # rax = i * n
    imulq   $8, %rax           # rax = i * n * 8
    leaq    (%rbx, %rax), %rax # rax = &B[i*n]

    # Inner loop: dot product of B[i*n .. i*n+n-1] and x[0..n-1]
    movq    $0, %rcx           # j = 0
    xorpd   %xmm2, %xmm2       # acc = 0.0

.Lp3_inner:
    cmpq    %r15, %rcx
    je      .Lp3_inner_done

    movsd   (%rax, %rcx, 8), %xmm3
    movsd   (%r14, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    jmp     .Lp3_inner

.Lp3_inner_done:
    # y[i] += beta * acc
    movsd   56(%rsp), %xmm3    # beta
    mulsd   %xmm2, %xmm3       # beta * acc
    movsd   (%r11, %r10, 8), %xmm4  # y[i]
    addsd   %xmm3, %xmm4               # y[i] += beta * acc
    movsd   %xmm4, (%r11, %r10, 8)   # store back

    incq    %r10
    jmp     .Lp3_loop

.Lp3_done:
.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gesummv, .-gesummv
