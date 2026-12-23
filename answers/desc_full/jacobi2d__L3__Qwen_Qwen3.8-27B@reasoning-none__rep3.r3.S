    .text
    .globl jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save original pointers
    # r14 = A, r15 = B
    movq    %rdx, %r14
    movq    %rcx, %r15

    # rdi = tsteps
    # rsi = n

    # Precompute n*8 (row stride in bytes)
    movq    %rsi, %rbx
    shlq    $3, %rbx              # rbx = n * 8

    # Load 0.2 as a double into xmm0
    movsd   .LC0(%rip), %xmm0

    # Main loop over tsteps
    testq   %rdi, %rdi
    je      .tsteps_done

    # We'll swap the role of A and B each pass within a timestep.
    # For each timestep:
    #   Pass 1: read from r14, write to r15
    #   Pass 2: read from r15, write to r14
    # After both passes, A and B are updated.

    # We need i from 1 to n-2 inclusive.
    # Let last_i = n-2.

.tsteps_loop:
    # Pass 1: src = r14, dst = r15
    # Outer loop: i = 1 to n-2
    movq    $1, %r12
    leaq    -2(%rsi), %r10        # r10 = n-2

.i_loop_p1:
    cmpq    %r10, %r12
    ja      .i_loop_p1_done

    # Compute base offset for row i: i * n * 8
    movq    %r12, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8               # r8 = i * n * 8

    # Row pointers:
    # src_row_i_minus_1 = r14 + r8 - rbx
    # src_row_i         = r14 + r8
    # src_row_i_plus_1  = r14 + r8 + rbx
    # dst_row_i         = r15 + r8

    leaq    0(%r14, %r8, 1), %rcx # rcx = src + i*n*8
    leaq    -%rbx(%rcx), %r9      # r9 = src + (i-1)*n*8
    leaq    %rbx(%rcx), %r11      # r11 = src + (i+1)*n*8
    leaq    0(%r15, %r8, 1), %rdx # rdx = dst + i*n*8

    # Inner loop: j = 1 to n-2
    movq    $1, %r8               # j = 1

.j_loop_p1:
    cmpq    %r10, %r8
    ja      .j_loop_p1_done

    # j * 8
    shlq    $3, %r8               # Wait, r8 is j, we need j*8. But we'll reuse differently.
    # Actually, let's use a separate register or compute differently.
    # Let me restructure: keep j in r8, compute offset in another way.
    # Let's use r8 for j, and compute j*8 in rbx temporarily? No, rbx is n*8.
    # Let me use a different approach: store j*8 directly.
    # Actually, let me re-do this section.

    # Restart inner loop logic:
    # I'll use r8 for j, and compute j*8 into a temp.
    # But I don't have many registers. Let me use r8 for j, and the offset can be computed as j*8.
    # Since we're in AT&T syntax, let me just do:
    #   offset = j * 8
    # I'll compute it in r8 itself by shifting, but then I lose j.
    # Better: keep j in r12? No, r12 is i.
    # Let me use r8 for j, and compute j*8 in %rax? rax is volatile.
    # Actually, let me just use r8 for j and compute the byte offset inline.

    # Let me redo the inner loop properly:
    movq    $1, %r8               # j = 1

    .j_loop_p1_retry:
    cmpq    %r10, %r8
    ja      .j_loop_p1_done

    # Compute byte offset = j * 8
    movq    %r8, %rax
    shlq    $3, %rax              # rax = j * 8

    # Load five values
    movsd   0(%r9, %rax, 1),   %xmm1   # src[i-1][j]
    movsd   -8(%rcx, %rax, 1), %xmm2   # src[i][j-1]
    movsd   0(%rcx, %rax, 1),  %xmm3   # src[i][j]
    movsd   8(%rcx, %rax, 1),  %xmm4   # src[i][j+1]
    movsd   0(%r11, %rax, 1),  %xmm5   # src[i+1][j]

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store
    movsd   %xmm1, 0(%rdx, %rax, 1)

    incq    %r8
    jmp     .j_loop_p1_retry

.j_loop_p1_done:
    incq    %r12
    jmp     .i_loop_p1

.i_loop_p1_done:
    # Pass 2: src = r15, dst = r14
    movq    $1, %r12
    leaq    -2(%rsi), %r10        # r10 = n-2

.i_loop_p2:
    cmpq    %r10, %r12
    ja      .i_loop_p2_done

    movq    %r12, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8               # r8 = i * n * 8

    leaq    0(%r15, %r8, 1), %rcx # rcx = src + i*n*8
    leaq    -%rbx(%rcx), %r9      # r9 = src + (i-1)*n*8
    leaq    %rbx(%rcx), %r11      # r11 = src + (i+1)*n*8
    leaq    0(%r14, %r8, 1), %rdx # rdx = dst + i*n*8

    movq    $1, %r8               # j = 1

    .j_loop_p2_retry:
    cmpq    %r10, %r8
    ja      .j_loop_p2_done

    movq    %r8, %rax
    shlq    $3, %rax              # rax = j * 8

    movsd   0(%r9, %rax, 1),   %xmm1   # src[i-1][j]
    movsd   -8(%rcx, %rax, 1), %xmm2   # src[i][j-1]
    movsd   0(%rcx, %rax, 1),  %xmm3   # src[i][j]
    movsd   8(%rcx, %rax, 1),  %xmm4   # src[i][j+1]
    movsd   0(%r11, %rax, 1),  %xmm5   # src[i+1][j]

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    mulsd   %xmm0, %xmm1

    movsd   %xmm1, 0(%rdx, %rax, 1)

    incq    %r8
    jmp     .j_loop_p2_retry

.j_loop_p2_done:
    incq    %r12
    jmp     .i_loop_p2

.i_loop_p2_done:
    # Decrement tsteps
    decq    %rdi
    jne     .tsteps_loop

.tsteps_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
.LC0:
    .value 0x3FCCCCCCCCCCCCCC, 8   # 0.2 as IEEE 754 double

    .section .note.GNU-stack,"",@progbits
