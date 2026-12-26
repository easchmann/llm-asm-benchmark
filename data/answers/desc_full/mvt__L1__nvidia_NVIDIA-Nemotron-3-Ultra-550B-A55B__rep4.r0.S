.section .text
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

    # Arguments (System V AMD64 ABI):
    #   rdi = n (long)
    #   rsi = x1 (double*)
    #   rdx = x2 (double*)
    #   rcx = y_1 (const double*)
    #   r8  = y_2 (const double*)
    #   r9  = A  (const double*, row-major n x n)

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r14          # r14 = y_1
    movq    %r8,  %r15          # r15 = y_2
    # r9 = A (keep in r9)

    # ============================================================
    # Compute x1 += A * y_1   (row-wise dot products)
    # ============================================================
    xorq    %rax, %rax          # i = 0
.loop_x1_outer:
    cmpq    %rbx, %rax
    jge     .end_x1_outer

    # Load initial x1[i] into scalar accumulator (xmm3)
    vmovsd  (%r12,%rax,8), %xmm3

    # Zero vector accumulator (ymm0) for 4 partial sums
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute base address of row i: A + i * n * 8
    movq    %rax, %r10
    imulq   %rbx, %r10          # r10 = i * n
    shlq    $3, %r10            # r10 = i * n * 8 (bytes)
    addq    %r9, %r10           # r10 = &A[i*n]

    xorq    %rcx, %rcx          # j = 0

    # Vectorized inner loop (process 4 doubles per iteration)
.loop_x1_vec:
    # Check if j <= n-4
    leaq    -4(%rbx), %r11      # r11 = n-4 (signed)
    cmpq    %r11, %rcx
    jg      .x1_vec_done

    vmovupd (%r14,%rcx,8), %ymm1    # load y_1[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm2    # load A[i*n + j .. +3]
    vmulpd  %ymm1, %ymm2, %ymm1     # ymm1 = y_1 * A_row
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate partial sums
    addq    $4, %rcx
    jmp     .loop_x1_vec

.x1_vec_done:
    # Horizontal sum of ymm0 (4 partial sums) into xmm0
    vextractf128 $1, %ymm0, %xmm4   # high 128 bits -> xmm4
    vaddpd  %xmm4, %xmm0, %xmm0     # add low and high halves
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> xmm0[0] = total sum
    vaddsd  %xmm0, %xmm3, %xmm3     # add to scalar accumulator

    # Remainder loop for j not multiple of 4
.x1_scalar_loop:
    cmpq    %rbx, %rcx
    jge     .x1_scalar_done
    vmovsd  (%r14,%rcx,8), %xmm1
    vmulsd  (%r10,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .x1_scalar_loop

.x1_scalar_done:
    # Store result back to x1[i]
    vmovsd  %xmm3, (%r12,%rax,8)

    incq    %rax
    jmp     .loop_x1_outer

.end_x1_outer:

    # ============================================================
    # Compute x2 += A^T * y_2   (column-wise dot products)
    # Implemented as: for each row j, add y_2[j] * row_j to x2
    # ============================================================
    xorq    %rax, %rax          # j = 0
.loop_x2_outer:
    cmpq    %rbx, %rax
    jge     .end_x2_outer

    # Broadcast y_2[j] to all lanes of ymm5
    vmovsd  (%r15,%rax,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Compute base address of row j: A + j * n * 8
    movq    %rax, %r10
    imulq   %rbx, %r10
    shlq    $3, %r10
    addq    %r9, %r10           # r10 = &A[j*n]

    xorq    %rcx, %rcx          # i = 0

    # Vectorized inner loop (process 4 elements of x2 and row j at a time)
.loop_x2_vec:
    leaq    -4(%rbx), %r11      # r11 = n-4 (signed)
    cmpq    %r11, %rcx
    jg      .x2_vec_done

    vmovupd (%r13,%rcx,8), %ymm6    # load x2[i..i+3]
    vmovupd (%r10,%rcx,8), %ymm7    # load A[j*n + i .. +3]
    vmulpd  %ymm5, %ymm7, %ymm7     # ymm7 = y_2[j] * A_row_chunk
    vaddpd  %ymm7, %ymm6, %ymm6     # accumulate into x2 chunk
    vmovupd %ymm6, (%r13,%rcx,8)    # store back
    addq    $4, %rcx
    jmp     .loop_x2_vec

.x2_vec_done:
    # Remainder loop for i not multiple of 4
.x2_scalar_loop:
    cmpq    %rbx, %rcx
    jge     .x2_scalar_done
    vmovsd  (%r13,%rcx,8), %xmm6
    vmovsd  (%r10,%rcx,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rcx,8)
    incq    %rcx
    jmp     .x2_scalar_loop

.x2_scalar_done:
    incq    %rax
    jmp     .loop_x2_outer

.end_x2_outer:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
