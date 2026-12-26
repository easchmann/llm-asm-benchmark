    .text
    .globl heat3d
    .type heat3d,@function

    .section .rodata
.LC0:
    .double 0.25
.LC1:
    .double 0.125

    .text
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Store arguments and derived values
    movq    %rdi, -8(%rbp)      # tsteps
    movq    %rsi, -16(%rbp)     # n
    movq    %rdx, -40(%rbp)     # A
    movq    %rcx, -48(%rbp)     # B

    # n2 = n * n
    movq    %rsi, %rax
    imulq   %rsi, %rax
    movq    %rax, -24(%rbp)     # n2

    # n-2 (limit for interior)
    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, -32(%rbp)     # n-2

    # tsteps loop counter
    movq    -8(%rbp), %r14

.Ltsteps:
    testq   %r14, %r14
    jle     .Lend_tsteps

    # Pass 1: B = update(A)   src = A, dst = B
    movq    -40(%rbp), %rbx    # src = A
    movq    -48(%rbp), %r12    # dst = B
    UPDATE_PASS

    # Pass 2: A = update(B)   src = B, dst = A
    movq    -48(%rbp), %rbx    # src = B
    movq    -40(%rbp), %r12    # dst = A
    UPDATE_PASS

    decq    %r14
    jmp     .Ltsteps

.Lend_tsteps:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Update pass macro: src = %rbx, dst = %r12
.macro UPDATE_PASS
    # Load constants -- n, n2, limit
    movq    -16(%rbp), %r8     # n
    movq    -24(%rbp), %r9     # n2
    movq    -32(%rbp), %r10    # n-2

    # i loop (1 .. n-2)
    movq    $1, %r13
.Li_loop:
    cmpq    %r10, %r13
    jg      .Lend_i

    # j loop
    movq    $1, %r14
.Lj_loop:
    cmpq    %r10, %r14
    jg      .Lend_j

    # k loop
    movq    $1, %r15
.Lk_loop:
    cmpq    %r10, %r15
    jg      .Lend_k

    # Compute offset = i*n2 + j*n + k
    movq    %r13, %rax
    imulq   %r9, %rax           # i*n2
    movq    %r14, %rcx
    imulq   %r8, %rcx           # j*n
    addq    %rcx, %rax
    addq    %r15, %rax          # rax = offset

    # Load center A[i,j,k]
    movq    %rbx, %rdx
    addq    %rax, %rdx
    movsd   (%rdx), %xmm0       # center

    # sum = 0
    xorpd   %xmm1, %xmm1

    # A[i-1,j,k]
    movq    %r13, %r11
    subq    $1, %r11
    imulq   %r9, %r11           # (i-1)*n2
    addq    %rcx, %r11          # + j*n
    addq    %r15, %r11          # + k
    addq    %rbx, %r11
    movsd   (%r11), %xmm2
    addsd   %xmm2, %xmm1

    # A[i+1,j,k]
    movq    %r13, %r11
    addq    $1, %r11
    imulq   %r9, %r11
    addq    %rcx, %r11
    addq    %r15, %r11
    addq    %rbx, %r11
    movsd   (%r11), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j-1,k]
    movq    %r14, %r11
    subq    $1, %r11
    imulq   %r8, %r11           # (j-1)*n
    movq    %r13, %rdi
    imulq   %r9, %rdi           # i*n2
    addq    %rdi, %r11
    addq    %r15, %r11
    addq    %rbx, %r11
    movsd   (%r11), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j+1,k]
    movq    %r14, %r11
    addq    $1, %r11
    imulq   %r8, %r11           # (j+1)*n
    movq    %r13, %rdi
    imulq   %r9, %rdi
    addq    %rdi, %r11
    addq    %r15, %r11
    addq    %rbx, %r11
    movsd   (%r11), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j,k-1]
    movq    %rbx, %r11
    addq    %rax, %r11
    subq    $1, %r11
    movsd   (%r11), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j,k+1]
    movq    %rbx, %r11
    addq    %rax, %r11
    addq    $1, %r11
    movsd   (%r11), %xmm2
    addsd   %xmm2, %xmm1

    # new = 0.25*center + 0.125*sum
    movsd   .LC0(%rip), %xmm2    # 0.25
    mulsd   %xmm0, %xmm2          # 0.25*center
    movsd   .LC1(%rip), %xmm3    # 0.125
    mulsd   %xmm1, %xmm3          # 0.125*sum
    addsd   %xmm2, %xmm3          # new

    # store to dst + offset
    movq    %r12, %r11
    addq    %rax, %r11
    movsd   %xmm3, (%r11)

    incq    %r15
    jmp     .Lk_loop

.Lend_k:
    incq    %r14
    jmp     .Lj_loop

.Lend_j:
    incq    %r13
    jmp     .Li_loop

.Lend_i:
.endm

    .size   heat3d, .-heat3d
