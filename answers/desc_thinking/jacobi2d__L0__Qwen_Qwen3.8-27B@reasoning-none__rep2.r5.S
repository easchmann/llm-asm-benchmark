    .file   "jacobi2d.S"
    .globl  jacobi2d
    .type   jacobi2d, @function

# System V x86-64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Load arguments
    movq    %rdi, %r12        # r12 = tsteps
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    # constant 0.2 in double
    movsd   .Lconst_0_2(%rip), %xmm0

    # r8 = n * 8 (byte offset per row)
    movq    %r13, %r8
    shlq    $3, %r8

    # r9 = n - 1
    leaq    -1(%r13), %r9

    # Loop over tsteps
.Louter_loop:
    cmpq    $0, %r12
    jle     .Ldone

    # === Pass 1: compute B from A ===
    movq    $1, %rax          # i = 1
.Lpass1_i:
    cmpq    %r9, %rax
    jge     .Lpass2_start

    movq    $1, %rbx          # j = 1
.Lpass1_j:
    cmpq    %r9, %rbx
    jge     .Lpass1_next_i

    # idx = i * n + j
    imulq   %r13, %rax
    addq    %rbx, %rax        # rax = idx

    # Save idx in r10 for later use (for idx-n computation)
    movq    %rax, %r10
    subq    %r13, %r10        # r10 = idx - n

    # Load and sum 5 neighbors from A
    movsd   0(%r14, %rax, 8), %xmm1        # A[idx]
    addsd   -8(%r14, %rax, 8), %xmm1       # A[idx-1]
    addsd   8(%r14, %rax, 8), %xmm1        # A[idx+1]

    # A[idx+n] = A at index idx + n
    leaq    (%r10, %r13), %r11
    movsd   0(%r14, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # A[idx-n] = A at index idx - n
    movsd   0(%r14, %r10, 8), %xmm2
    addsd   %xmm2, %xmm1

    # * 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[idx]
    movsd   %xmm1, 0(%r15, %rax, 8)

    incq    %rbx
    jmp     .Lpass1_j

.Lpass1_next_i:
    incq    %rax
    jmp     .Lpass1_i

.Lpass2_start:
    # === Pass 2: compute A from B ===
    movq    $1, %rax          # i = 1
.Lpass2_i:
    cmpq    %r9, %rax
    jge     .Linner_done

    movq    $1, %rbx          # j = 1
.Lpass2_j:
    cmpq    %r9, %rbx
    jge     .Lpass2_next_i

    # idx = i * n + j
    imulq   %r13, %rax
    addq    %rbx, %rax        # rax = idx

    # Save idx in r10 for later use (for idx-n computation)
    movq    %rax, %r10
    subq    %r13, %r10        # r10 = idx - n

    # Load and sum 5 neighbors from B
    movsd   0(%r15, %rax, 8), %xmm1        # B[idx]
    addsd   -8(%r15, %rax, 8), %xmm1       # B[idx-1]
    addsd   8(%r15, %rax, 8), %xmm1        # B[idx+1]

    # B[idx+n] = B at index idx + n
    leaq    (%r10, %r13), %r11
    movsd   0(%r15, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1

    # B[idx-n] = B at index idx - n
    movsd   0(%r15, %r10, 8), %xmm2
    addsd   %xmm2, %xmm1

    # * 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[idx]
    movsd   %xmm1, 0(%r14, %rax, 8)

    incq    %rbx
    jmp     .Lpass2_j

.Lpass2_next_i:
    incq    %rax
    jmp     .Lpass2_i

.Linner_done:
    # Decrement tsteps
    decq    %r12
    jmp     .Louter_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lconst_0_2:
    .double 0.2

    .size   jacobi2d, .Ldone - jacobi2d
