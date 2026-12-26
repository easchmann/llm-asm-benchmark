.globl mvt
.text

mvt:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to persistent registers
    movq   %rdi, %rbx          # n
    movq   %rsi, %r12          # x1
    movq   %rdx, %r13          # x2
    movq   %rcx, %r14          # y_1
    movq   %r8,  %r15          # y_2
    # keep r9 = A (caller-saved, but no calls inside)

    # Compute byte stride for one row of A: 8*n
    leaq   (%rbx,%rbx,4), %rax     # 5*n
    leaq   (%rax,%rax,1), %rax      # 10*n   (we'll just do shift/add more simply)
    # Actually compute 8*n directly:
    movq   %rbx, %r10
    shlq   $3, %r10                 # r10 = 8*n  (byte stride)

    # ------------------------------------------------------------
    # Pass 1:  x1[i] += sum_j A[i*n + j] * y_1[j]
    # ------------------------------------------------------------
    xorq   %r11, %r11               # i = 0
    movq   %r9, %r8                 # row pointer = A

.L_pass1_row:
    cmpq   %rbx, %r11
    jge    .L_pass2_start

    # initialize vector accumulator to zero (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0

    # scalar tail accumulator (zeroed) — we'll add into it at the end
    vxorpd %xmm5, %xmm5, %xmm5

    xorq   %rdx, %rdx               # j = 0

    # vector loop: while (j + 4 <= n)
.L_pass1_vec:
    leaq   4(%rdx), %rcx
    cmpq   %rbx, %rcx
    jg     .L_pass1_tail

    vmovupd (%r8,%rdx,8), %ymm1     # A[i*n + j .. j+3]
    vmovupd (%r14,%rdx,8), %ymm2    # y_1[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdx
    jmp     .L_pass1_vec

.L_pass1_tail:
    # scalar tail: for ( ; j < n; j++ )
    cmpq   %rbx, %rdx
    jge    .L_pass1_reduce

    vmovsd  (%r8,%rdx,8), %xmm3
    vmovsd  (%r14,%rdx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    incq    %rdx
    jmp     .L_pass1_tail

.L_pass1_reduce:
    # horizontal sum of ymm0 -> lower 64 bits of xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # add scalar tail accumulator
    vaddsd  %xmm5, %xmm0, %xmm0

    # x1[i] += result
    vmovsd  (%r12,%r11,8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r11,8)

    # next row
    incq    %r11
    addq    %r10, %r8               # advance row pointer by 8*n bytes
    jmp     .L_pass1_row

    # ------------------------------------------------------------
    # Pass 2:  x2[j] += A[i*n + j] * y_2[i]   (i.e., A^T * y_2)
    # ------------------------------------------------------------
.L_pass2_start:
    xorq   %r11, %r11               # i = 0
    movq   %r9, %r8                 # row pointer = A (reset)

.L_pass2_row:
    cmpq   %rbx, %r11
    jge    .L_done

    # load and broadcast y_2[i]
    vmovsd  (%r15,%r11,8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    xorq   %rdx, %rdx               # j = 0

    # vector loop: while (j + 4 <= n)
.L_pass2_vec:
    leaq   4(%rdx), %rcx
    cmpq   %rbx, %rcx
    jg     .L_pass2_tail

    vmovupd (%r8,%rdx,8), %ymm1     # A[i*n + j .. j+3]
    vmulpd  %ymm6, %ymm1, %ymm1

    vmovupd (%r13,%rdx,8), %ymm2    # load current x2[j .. j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rdx,8)    # store back

    addq    $4, %rdx
    jmp     .L_pass2_vec

.L_pass2_tail:
    # scalar tail: for ( ; j < n; j++ )
    cmpq   %rbx, %rdx
    jge    .L_pass2_next_row

    vmovsd  (%r8,%rdx,8), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1

    vmovsd  (%r13,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rdx,8)

    incq    %rdx
    jmp     .L_pass2_tail

.L_pass2_next_row:
    incq    %r11
    addq    %r10, %r8               # advance row pointer
    jmp     .L_pass2_row

.L_done:
    # Restore callee-saved registers
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret
