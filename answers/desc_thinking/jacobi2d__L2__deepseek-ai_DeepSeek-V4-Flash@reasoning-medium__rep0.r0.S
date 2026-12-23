    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               # local space for vector_count, remainder

    # Save arguments
    movq    %rdi, %r12              # tsteps
    movq    %rsi, %r13              # n
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # B

    # Compute row_stride = n * 8
    movq    %r13, %rbx
    shlq    $3, %rbx

    # interior_rows = n - 2
    leaq    -2(%r13), %rbp

    # vector_count = (n-2) >> 2
    movq    %rbp, %rax
    shrq    $2, %rax
    movq    %rax, (%rsp)

    # remainder = (n-2) & 3
    movq    %rbp, %rax
    andq    $3, %rax
    movq    %rax, 8(%rsp)

    # Outer loop over tsteps
.Ltsteps_loop:
    testq   %r12, %r12
    jle     .Ldone

    # ---------- Compute B from A ----------
    # Initialize pointers for i=1
    movq    %r14, %r9               # a_prev = A
    leaq    (%r14,%rbx), %r8        # a_cur  = A + row_stride
    leaq    (%r14,%rbx,2), %r10     # a_next = A + 2*row_stride
    leaq    (%r15,%rbx), %r11       # b_cur  = B + row_stride
    movq    $1, %rcx                # i = 1

.Lrow_loop_B:
    cmpq    %rbp, %rcx
    jg      .Ldone_B

    # Process interior columns: j = 1 .. n-2
    movq    $1, %rdx                # j = 1

    # Vector loop (4 doubles at a time)
    movq    (%rsp), %rsi            # vector_count
    testq   %rsi, %rsi
    jz      .Lscalar_B

.Lvector_loop_B:
    leaq    (,%rdx,8), %rax         # offset = j*8
    vmovupd (%r8,%rax), %ymm0       # a_cur[j]
    vmovupd -8(%r8,%rax), %ymm1     # a_cur[j-1]
    vmovupd 8(%r8,%rax), %ymm2      # a_cur[j+1]
    vmovupd (%r9,%rax), %ymm3       # a_prev[j]
    vmovupd (%r10,%rax), %ymm4      # a_next[j]

    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vbroadcastsd .LC0(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rax)

    addq    $4, %rdx
    decq    %rsi
    jnz     .Lvector_loop_B

.Lscalar_B:
    movq    8(%rsp), %rsi           # remainder
    testq   %rsi, %rsi
    jz      .Lrow_end_B

.Lscalar_loop_B:
    leaq    (,%rdx,8), %rax
    movsd   (%r8,%rax), %xmm0
    addsd   (%r9,%rax), %xmm0
    addsd   (%r10,%rax), %xmm0
    addsd   -8(%r8,%rax), %xmm0
    addsd   8(%r8,%rax), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r11,%rax)
    incq    %rdx
    decq    %rsi
    jnz     .Lscalar_loop_B

.Lrow_end_B:
    # Advance to next row
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    addq    %rbx, %r11
    incq    %rcx
    jmp     .Lrow_loop_B

.Ldone_B:

    # ---------- Compute A from B ----------
    # Initialize pointers for i=1
    movq    %r15, %r9               # s_prev = B
    leaq    (%r15,%rbx), %r8        # s_cur  = B + row_stride
    leaq    (%r15,%rbx,2), %r10     # s_next = B + 2*row_stride
    leaq    (%r14,%rbx), %r11       # d_cur  = A + row_stride
    movq    $1, %rcx                # i = 1

.Lrow_loop_A:
    cmpq    %rbp, %rcx
    jg      .Ldone_A

    movq    $1, %rdx                # j = 1

    # Vector loop
    movq    (%rsp), %rsi
    testq   %rsi, %rsi
    jz      .Lscalar_A

.Lvector_loop_A:
    leaq    (,%rdx,8), %rax
    vmovupd (%r8,%rax), %ymm0       # s_cur[j]
    vmovupd -8(%r8,%rax), %ymm1     # s_cur[j-1]
    vmovupd 8(%r8,%rax), %ymm2      # s_cur[j+1]
    vmovupd (%r9,%rax), %ymm3       # s_prev[j]
    vmovupd (%r10,%rax), %ymm4      # s_next[j]

    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    vbroadcastsd .LC0(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rax)

    addq    $4, %rdx
    decq    %rsi
    jnz     .Lvector_loop_A

.Lscalar_A:
    movq    8(%rsp), %rsi
    testq   %rsi, %rsi
    jz      .Lrow_end_A

.Lscalar_loop_A:
    leaq    (,%rdx,8), %rax
    movsd   (%r8,%rax), %xmm0
    addsd   (%r9,%rax), %xmm0
    addsd   (%r10,%rax), %xmm0
    addsd   -8(%r8,%rax), %xmm0
    addsd   8(%r8,%rax), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r11,%rax)
    incq    %rdx
    decq    %rsi
    jnz     .Lscalar_loop_A

.Lrow_end_A:
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    addq    %rbx, %r11
    incq    %rcx
    jmp     .Lrow_loop_A

.Ldone_A:
    decq    %r12
    jmp     .Ltsteps_loop

.Ldone:
    # Epilogue
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.2
    .size jacobi2d, .-jacobi2d
