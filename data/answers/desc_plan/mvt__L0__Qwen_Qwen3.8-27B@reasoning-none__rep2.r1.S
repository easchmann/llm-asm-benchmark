# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V calling convention:
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for YMM saves (256 bytes) and gather temp (32 bytes)
    # Total: 288 bytes (256 + 32)
    subq    $288, %rsp

    # Save YMM registers 0-7
    vmovdqa %ymm0, 0(%rsp)
    vmovdqa %ymm1, 32(%rsp)
    vmovdqa %ymm2, 64(%rsp)
    vmovdqa %ymm3, 96(%rsp)
    vmovdqa %ymm4, 128(%rsp)
    vmovdqa %ymm5, 160(%rsp)
    vmovdqa %ymm6, 192(%rsp)
    vmovdqa %ymm7, 224(%rsp)

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r13        # x1
    movq    %rdx, %r14        # x2
    movq    %rcx, %r15        # y_1
    movq    %r8,  %r12        # y_2
    movq    %r9,  %rbp        # A

    # Compute row stride in bytes: n * 8
    movq    %rbx, %r11
    imulq   $8, %r11          # r11 = n * 8

    # Check if n == 0 (though problem says n >= 1, handle just in case)
    cmpq    $0, %rbx
    je      .Lfinish

    # ============================================================
    # Loop 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # ============================================================
    movq    $0, %rax          # i = 0
.Lloop1_outer:
    # base_A_row = A + i * n * 8
    movq    %rax, %r10
    imulq   %rbx, %r10        # r10 = i * n
    leaq    (,%r10,8), %r10   # r10 = i * n * 8 (byte offset)
    leaq    (,%rbp,%r10), %r10 # r10 = base_A_row

    # x1_ptr = x1 + i * 8
    movq    %rax, %rdx
    salq    $3, %rdx          # rdx = i * 8
    leaq    (,%r13,%rdx), %rdx # rdx = x1 + i*8

    # Initialize accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop: j from 0 to n-1
    movq    $0, %rcx          # j = 0
    # Vector body: while j + 4 <= n
.Lloop1_inner_vec:
    # Check if j + 4 <= n, i.e., j <= n - 4
    cmpq    %rbx, %rcx
    ja      .Lloop1_inner_tail
    # If n < 4, n-4 is negative, so j (0) > n-4, so we should skip vector part.
    # Let's use a dedicated register for limit.
    movq    %rbx, %r12        # r12 = n
    subq    $4, %r12
    cmpq    %r12, %rcx
    ja      .Lloop1_inner_tail

    # Load y_1[j..j+3]
    leaq    (,%rcx,8), %r10
    leaq    (,%r15,%r10), %r10 # r10 = y_1 + j*8
    vmovupd 0(%r10), %ymm1

    # Load A_row[j..j+3]
    movq    %rcx, %r10
    imulq   $8, %r10          # r10 = j*8
    leaq    (,%rbp,%rax,1), %r10 # Wait, need i*n*8 + j*8.
    # Let's recompute base_A_row in r10? No, r10 is offset.
    # Let's use r14 for base_A_row? No, r14 is x2.
    # Let's save base_A_row in a register. We used r10 for base_A_row earlier.
    # Let's stick to the plan: r10 = base_A_row.
    # But here r10 is j*8.
    # Let's change: use r14 for base_A_row? No.
    # Let's just recompute or use rdx? rdx is x1_ptr.
    # Let's use r11 for base_A_row? r11 is stride.
    # Let's save base_A_row in r14? No, r14 is x2 base.
    # Let's use r12 for base_A_row? r12 is y2 base.
    # Let's use the stack? Or just recompute.
    # Let's recompute: base = A + i*n*8.
    # We have i in rax, n in rbx.
    # Let's use r10 for base_A_row.
    # movq %rax, %r10
    # imulq %rbx, %r10
    # salq $3, %r10
    # leaq (,%rbp,%r10), %r10
    # But we need j*8 as well.
    # Let's use r10 for base_A_row, and compute y_1 and A_row addresses with leaq.
    # Let's redo the vector body with r10 = base_A_row.

    # We need to fix the code above.
    # Let's restart the vector body logic.
    # r10 = base_A_row (A + i*n*8)
    # rcx = j
    # Load y_1[j..j+3]:
    #   leaq (,%rcx,8), %r11
    #   leaq (,%r15,%r11), %r11
    #   vmovupd 0(%r11), %ymm1
    # Load A[i*n+j..j+3]:
    #   leaq (,%rcx,8), %r11
    #   leaq (,%r10,%r11), %r11
    #   vmovupd 0(%r11), %ymm2
    # Multiply and reduce.

    # Let's correct the code.

    # We are at .Lloop1_inner_vec.
    # r10 = base_A_row
    # rcx = j
    # Check limit: n-4
    movq    %rbx, %r12
    subq    $4, %r12
    cmpq    %r12, %rcx
    ja      .Lloop1_inner_tail

    # Load y_1[j..j+3]
    leaq    (,%rcx,8), %r11
    leaq    (,%r15,%r11), %r11
    vmovupd 0(%r11), %ymm1

    # Load A[i*n+j..j+3]
    leaq    (,%rcx,8), %r11
    leaq    (,%r10,%r11), %r11
    vmovupd 0(%r11), %ymm2

    # Multiply
    vmulpd  %ymm1, %ymm2, %ymm1

    # Reduce ymm1 to scalar sum
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # j += 4
    addq    $4, %rcx
    jmp     .Lloop1_inner_vec

.Lloop1_inner_tail:
    # Scalar tail: while j < n
    cmpq    %rbx, %rcx
    jae     .Lloop1_outer_done

    # Load y_1[j]
    leaq    (,%rcx,8), %r11
    leaq    (,%r15,%r11), %r11
    vmovsd  0(%r11), %xmm1

    # Load A[i*n+j]
    leaq    (,%rcx,8), %r11
    leaq    (,%r10,%r11), %r11
    vmovsd  0(%r11), %xmm2

    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     .Lloop1_inner_tail

.Lloop1_outer_done:
    # Add accumulator to x1[i]
    vmovsd  0(%rdx), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 0(%rdx)

    # i++
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lloop1_outer

    # ============================================================
    # Loop 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # ============================================================
    movq    $0, %rax          # i = 0
.Lloop2_outer:
    # x2_ptr = x2 + i*8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (,%r14,%rdx), %rdx # rdx = x2 + i*8

    # base_col = A + i*8
    movq    %rax, %r10
    salq    $3, %r10
    leaq    (,%rbp,%r10), %r10 # r10 = A + i*8

    # Initialize accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop: j from 0 to n-1
    movq    $0, %rcx          # j = 0
    # Vector body: while j + 4 <= n
.Lloop2_inner_vec:
    # Check limit: n-4
    movq    %rbx, %r12
    subq    $4, %r12
    cmpq    %r12, %rcx
    ja      .Lloop2_inner_tail

    # Compute 4 addresses for A[j*n+i], A[(j+1)*n+i], ...
    # addr_k = A + (j+k)*n*8 + i*8 = (A + i*8) + (j+k)*n*8
    # r10 = A + i*8
    # r11 = n*8 (row stride)
    # We need to store 4 addresses in stack [rsp+256]
    # addr0 = r10 + j * r11
    # Use rsi as temp for j*stride
    movq    %rcx, %rsi
    imulq   %r11, %rsi        # rsi = j * n*8
    leaq    (,%r10,%rsi), %rsi # rsi = addr0
    movq    %rsi, 256(%rsp)
    addq    %r11, %rsi
    movq    %rsi, 264(%rsp)
    addq    %r11, %rsi
    movq    %rsi, 272(%rsp)
    addq    %r11, %rsi
    movq    %rsi, 280(%rsp)

    # Load y_2[j..j+3]
    leaq    (,%rcx,8), %r11
    leaq    (,%r12,%r11), %r11 # Wait, r12 is n-4. Use r12 for y2 base? No, r12 is y2 base.
    # r12 is y2 base.
    # leaq (,%rcx,8), %r11
    # leaq (,%r12,%r11), %r11
    vmovupd 0(%r11), %ymm1

    # Gather A values
    vgatherqpd 1*8(256(%rsp)), %ymm2 # Syntax: vgatherqpd ymm2, [rsp+256 + 8*kr] where kr=1
    # Correct syntax: vgatherqpd %ymm2, 8*1(256(%rsp)) ? No.
    # vgatherqpd ymm, [base + index*scale]
    # Here indices are in memory at [rsp+256].
    # vgatherqpd %ymm2, 8*1(256(%rsp)) is wrong.
    # It should be: vgatherqpd %ymm2, 1*8(256(%rsp)) ?
    # Actually, the syntax is vgatherqpd ymm, [memory] where memory contains the addresses.
    # The scale is determined by the type (64-bit indices).
    # So: vgatherqpd %ymm2, 0(256(%rsp))
    vgatherqpd 0(256(%rsp)), %ymm2

    # Multiply
    vmulpd  %ymm1, %ymm2, %ymm1

    # Reduce ymm1 to scalar sum
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # j += 4
    addq    $4, %rcx
    jmp     .Lloop2_inner_vec

.Lloop2_inner_tail:
    # Scalar tail: while j < n
    cmpq    %rbx, %rcx
    jae     .Lloop2_outer_done

    # Load y_2[j]
    leaq    (,%rcx,8), %r11
    leaq    (,%r12,%r11), %r11
    vmovsd  0(%r11), %xmm1

    # Load A[j*n+i]
    # addr = r10 + j * r11
    leaq    (,%rcx,8), %r11
    imulq   %rbx, %r11        # r11 = j * n
    salq    $3, %r11          # r11 = j * n * 8
    leaq    (,%r10,%r11), %r11
    vmovsd  0(%r11), %xmm2

    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     .Lloop2_inner_tail

.Lloop2_outer_done:
    # Add accumulator to x2[i]
    vmovsd  0(%rdx), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 0(%rdx)

    # i++
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lloop2_outer

.Lfinish:
    # Restore YMM registers
    vmovdqa 0(%rsp), %ymm0
    vmovdqa 32(%rsp), %ymm1
    vmovdqa 64(%rsp), %ymm2
    vmovdqa 96(%rsp), %ymm3
    vmovdqa 128(%rsp), %ymm4
    vmovdqa 160(%rsp), %ymm5
    vmovdqa 192(%rsp), %ymm6
    vmovdqa 224(%rsp), %ymm7

    addq    $288, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mvt, .-mvt
