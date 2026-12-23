.section .text
.global bicg
.type bicg, @function
bicg:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to callee-saved registers
    movq    %rdi, %rbx          # m
    movq    %rsi, %rbp          # n
    movq    %rcx, %r12          # s
    movq    %r9,  %r13          # p
    movq    %rdx, %r15          # A
    # 7th argument r is on stack at 56(%rsp) after 6 pushes
    movq    56(%rsp), %r10
    movq    %r10, %r14          # r

    # r8 = q (caller-saved, keep in r8)
    # Compute m8 = m * 8 (byte stride of a row)
    leaq    (,%rbx,8), %r10     # r10 = m8

    # ---------------------------------------------------------
    # Part 1: q = A * p   (q size n, p size m)
    # ---------------------------------------------------------
    xorq    %rcx, %rcx          # i = 0
    movq    %r15, %rdi          # row_ptr = A
.L_outer1:
    cmpq    %rbp, %rcx
    jge     .L_done1

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0
    xorq    %r9, %r9            # j = 0

    # Vector loop: process 4 doubles per iteration while j+4 <= m
    movq    %rbx, %r11
    subq    $4, %r11            # r11 = m-4
.L_vec_loop1:
    cmpq    %r11, %r9
    jg      .L_reduce1

    vmovupd (%r13,%r9,8), %ymm1     # load p[j:j+4]
    vmovupd (%rdi,%r9,8), %ymm2     # load A[i,j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3     # p * A
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate
    addq    $4, %r9
    jmp     .L_vec_loop1

.L_reduce1:
    # Horizontal reduction of ymm0 (4 lanes) -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    # Scalar remainder loop (while j < m)
    cmpq    %rbx, %r9
    jge     .L_store_q1

.L_scalar_loop1:
    movsd   (%r13,%r9,8), %xmm1     # p[j]
    mulsd   (%rdi,%r9,8), %xmm1     # p[j] * A[i,j]
    addsd   %xmm1, %xmm0            # accumulate into xmm0
    incq    %r9
    cmpq    %rbx, %r9
    jl      .L_scalar_loop1

.L_store_q1:
    movsd   %xmm0, (%r8,%rcx,8)     # q[i] = sum

    incq    %rcx
    addq    %r10, %rdi              # row_ptr += m8
    jmp     .L_outer1

.L_done1:

    # ---------------------------------------------------------
    # Part 2: s = A^T * r   (s size m, r size n)
    # ---------------------------------------------------------
    # Zero-initialize s[0..m-1]
    xorq    %rdi, %rdi            # j = 0 (reuse rdi)
    movq    %rbx, %r11
    subq    $4, %r11              # r11 = m-4
.L_zero_vec:
    cmpq    %r11, %rdi
    jg      .L_zero_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rdi,8)
    addq    $4, %rdi
    jmp     .L_zero_vec

.L_zero_scalar:
    cmpq    %rbx, %rdi
    jge     .L_outer2_start
    movq    $0, (%r12,%rdi,8)
    incq    %rdi
    jmp     .L_zero_scalar

.L_outer2_start:
    xorq    %rcx, %rcx            # i = 0
    movq    %r15, %rdi            # row_ptr = A
.L_outer2:
    cmpq    %rbp, %rcx
    jge     .L_done2

    # Load r_i = r[i] and broadcast to ymm0
    movsd   (%r14,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [r_i, r_i, r_i, r_i]

    xorq    %r9, %r9              # j = 0
    movq    %rbx, %r11
    subq    $4, %r11              # r11 = m-4
.L_vec_loop2:
    cmpq    %r11, %r9
    jg      .L_scalar_loop2

    vmovupd (%r12,%r9,8), %ymm1       # load s[j:j+4]
    vmovupd (%rdi,%r9,8), %ymm2       # load A[i,j:j+4]
    vmulpd  %ymm0, %ymm2, %ymm3       # r_i * A[i,j:j+4]
    vaddpd  %ymm3, %ymm1, %ymm1       # s += r_i*A
    vmovupd %ymm1, (%r12,%r9,8)       # store back
    addq    $4, %r9
    jmp     .L_vec_loop2

.L_scalar_loop2:
    cmpq    %rbx, %r9
    jge     .L_next_row2

    movsd   (%r12,%r9,8), %xmm1       # load s[j]
    movsd   %xmm0, %xmm2              # copy r_i (low lane)
    mulsd   (%rdi,%r9,8), %xmm2       # r_i * A[i,j]
    addsd   %xmm2, %xmm1              # s[j] += ...
    movsd   %xmm1, (%r12,%r9,8)       # store s[j]
    incq    %r9
    jmp     .L_scalar_loop2

.L_next_row2:
    incq    %rcx
    addq    %r10, %rdi            # row_ptr += m8
    jmp     .L_outer2

.L_done2:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
